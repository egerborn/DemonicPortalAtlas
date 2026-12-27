-- Demonic Portal Atlas 1.0.1 / Project Ebonhold 3.3.5a
local f = CreateFrame("Frame")
local db,index,state,pins=nil,{},{},{}
local clock,retryAt,packets,unknown=0,0,0,0
local mapNames={[0]="Eastern Kingdoms",[1]="Kalimdor",[530]="Outland",[571]="Northrend"}
local zone,miniPins,elapsedMini={}, {}, 0
local mapPending=true
local function say(s)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc993ffDemonic Atlas|r "..s)
end
-- The client can retain old TOC metadata across a UI reload.
local VERSION="1.0.1"
local releases="https://github.com/egerborn/DemonicPortalAtlas/releases/latest"
StaticPopupDialogs["DEMONIC_ATLAS_RELEASES"]={
    text="Demonic Portal Atlas v"..VERSION.."\nCopy the GitHub link with Ctrl+C.",
    button1=CLOSE or "Close",hasEditBox=true,timeout=0,whileDead=true,hideOnEscape=true,
    OnShow=function(self)
        local box=self.editBox or _G[self:GetName().."EditBox"]
        box:SetMaxLetters(128)
        box:SetText(releases)
        box:SetFocus()
        box:HighlightText()
    end,
    EditBoxOnEscapePressed=function(self) self:GetParent():Hide() end,
}
local function showReleases()
    StaticPopup_Show("DEMONIC_ATLAS_RELEASES")
end
local prefix="DAtlasVer1"
local sent,highest={},nil
local handle
local function connectUpdates()
    if not db.updates or type(EbonAPI)~="table" or type(EbonAPI.NewAddon)~="function" then return end
    local ok,h=pcall(EbonAPI.NewAddon,EbonAPI,"DemonicAtlas",nil,nil,{
        updates=true,version=VERSION,url=releases,icon="Interface\\AddOns\\DemonicAtlas\\Portal"
    })
    if ok and type(h)=="table" and type(h.AvailableUpdate)=="function" then handle=h end
end
local function versionStatus()
    if not db.updates then return "Update notices disabled." end
    if handle then
        local ok,v=pcall(handle.AvailableUpdate,handle)
        if ok and type(v)=="string" then return "EbonAPI reports v"..v.."." end
        return "EbonAPI connected. No newer version reported."
    end
    return highest and ("Players report v"..highest..".") or "Guild and group checks active."
end
local reports={}
local function number(v)
    if type(v)~="string" or #v>14 then return end
    local a,b,c=v:match("^(%d+)%.(%d+)%.(%d+)$")
    if a and #a<=4 and #b<=4 and #c<=4 then return tonumber(a)*100000000+tonumber(b)*10000+tonumber(c) end
end
local function member(channel)
    if channel=="GUILD" then return IsInGuild and IsInGuild() end
    if channel=="RAID" then return GetNumRaidMembers and GetNumRaidMembers()>0 end
    if channel=="PARTY" then return GetNumPartyMembers and GetNumPartyMembers()>0 end
end
local function broadcast(channel)
    if handle or not db.updates or not SendAddonMessage or not member(channel) then return end
    local now=GetTime()
    if sent[channel] and now-sent[channel]<60 then return end
    sent[channel]=now
    SendAddonMessage(prefix,VERSION,channel)
end
local function receiveVersion(v,channel,sender)
    if handle or not db.updates or not sender or sender==UnitName("player") or not member(channel) then return end
    local theirs,ours=number(v),number(VERSION)
    if not theirs or not ours then return end
    if theirs<ours then broadcast(channel) return end
    if theirs<=ours or (highest and theirs<=number(highest)) then return end
    if not reports[v] then reports[v]=sender return end
    if reports[v]==sender then return end
    highest=v
    if db.lastVersionNotice==v then return end
    db.lastVersionNotice=v
    say("Two players report v"..v..". You have v"..VERSION..". Type /da version for the GitHub release link.")
end
local function checkVersions()
    broadcast("GUILD")
    broadcast(member("RAID") and "RAID" or "PARTY")
end
local function count(t)
    local n=0
    for _ in pairs(t) do n=n+1 end
    return n
end
local function build()
    local data = ProjectEbonhold and ProjectEbonhold.PortalData
    if type(data)~="table" then return end
    local found={}
    for area,zone in pairs(data) do
        if type(zone)=="table" and type(zone.portals)=="table" then
            for _,p in pairs(zone.portals) do
                if type(p)=="table" then
                    local id,x,y,m=tonumber(p.id),tonumber(p.x),tonumber(p.y),tonumber(zone.map)
                    if id and x and y and m then
                        found[id]={x=x,y=y,map=m,area=tonumber(area)}
                    end
                end
            end
        end
    end
    if next(found) then index=found end
end
local announce,opening
local reported,usedAt={},{}
local function learn(id,manual)
    if not id or not index[id] or db.hidden[id] or db.known[id]=="personal" then return end
    db.known[id]="personal"
    if db.notify and not manual then announce(id,"discovery") end
end
local logNames={["1294"]="list",["1295"]="state",["1296"]="seen",["1297"]="used"}
local function record(event,raw)
    local log=db.capture
    if not log or not log.active then return end
    local stamp=time()
    if stamp>=log.expires then event,raw="timeout",nil end
    local entry={event=event,at=stamp,ms=math.floor((GetTime()-log.tick)*1000+.5),raw=raw}
    entry.zone=GetZoneText and GetZoneText() or nil
    entry.map=GetMapInfo()
    if raw then
        local opcode,map,body=raw:match("^(129[4567])\t?(%d+)|(.*)$")
        entry.op=tonumber(opcode)
        entry.serverMap=tonumber(map)
        if opcode=="1296" or opcode=="1297" then
            entry.id=tonumber(body)
            if opcode=="1297" then log.lastUse=entry.id end
        end
        log.messages=log.messages+1
    end
    local rows=log.rows
    rows[#rows+1]=entry
    if event=="stop" or event=="logout" or event=="timeout" or #rows>=2000 then
        log.active=false
        log.reason=#rows>=2000 and "limit" or event
        if event~="logout" then say("Portal capture stopped ("..log.reason.."). /reload to save.") end
    end
end
local function logCommand(arg)
    local log=db.capture
    if arg=="start" then
        if log and log.active then say("Already logging. /da log mark to mark a completion.") return end
        local now=time()
        db.capture={active=true,started=now,expires=now+1800,tick=GetTime(),messages=0,rows={}}
        record("start")
        say("Logging portal messages for up to 30 minutes. /da log mark after completion. /reload to finish.")
    elseif arg=="clear" then
        db.capture=nil
        say("Portal capture cleared.")
    elseif arg=="mark" or arg=="stop" then
        if not log or not log.active then say("No active capture. /da log start") return end
        record(arg)
        if arg=="mark" and log.active then say("Completion marked. Keep logging for follow-up reports.") end
    elseif log then
        say("Capture "..(log.active and "running" or "stopped")..", "..log.messages.." portal messages. Last use ID: "..tostring(log.lastUse or "none"))
        say("/da log start, mark, stop or clear. Starting again replaces a stopped capture.")
    else
        say("No capture. /da log start")
    end
end
-- Groups are delivered independently of the displayed map. A fragment
-- boundary may fall inside a decimal ID, so join bytes before parsing.
local groups,snapshots,changed,engaged={},{},{},{}
local serial,fragments,assembled,dropped=0,0,0,0
local function expireGroups(now)
    for k,g in pairs(groups) do
        if now-g.start>=10 then
            if not g.done then dropped=dropped+1 end
            groups[k]=nil
        end
    end
end
local function unpackPortal(raw)
    serial=serial+1
    local op,key,i,n,data=raw:match("^(129[45])\t@(%x+)\t(%x+)/(%x+)\t(.*)$")
    if not op then return raw,serial end
    fragments=fragments+1
    -- Ebonhold encodes both counters in hex, even when they contain only digits.
    i,n=tonumber(i,16),tonumber(n,16)
    if n<1 or n>256 or i<1 or i>n or #data>255 then dropped=dropped+1 return end
    local now=GetTime()
    expireGroups(now)
    key=op..":"..key:upper()
    local g=groups[key]
    if not g then
        if count(groups)>=64 then dropped=dropped+1 return end
        g={start=now,seq=serial,total=n,parts={},got=0}
        groups[key]=g
    end
    if g.done then return end
    if n~=g.total or (g.parts[i] and g.parts[i]~=data) then
        g.done=true
        dropped=dropped+1
        return
    end
    if g.parts[i] then return end
    g.parts[i]=data
    g.got=g.got+1
    if g.got~=n then return end
    local joined=table.concat(g.parts,"",1,n)
    g.done,g.parts=true,nil
    assembled=assembled+1
    return op.."\t"..joined,g.seq
end

local function isOpen(id)
    local p=index[id]
    local snap=p and snapshots[p.map]
    if snap then return snap.ids[id] end
    return reported[id] and GetTime()-reported[id]<60
end
local function liveMap(m)
    return db.live and snapshots[m]~=nil
end
local function availableLine(m)
    local snap=snapshots[m]
    if not snap then return "Waiting for a server list" end
    local mapped,total=0,0
    for id in pairs(snap.ids) do
        total=total+1
        if index[id] and index[id].map==m then mapped=mapped+1 end
    end
    return string.format("Map %d   %d open   %d mapped   list age %ds",m,total,mapped,GetTime()-snap.at)
end
-- Ebonhold CS 1294 has no body. A returned SS list, not a local send,
-- is the evidence that the atlas has actually refreshed.
local function ageText(map)
    local snap=map and snapshots[map]
    if not snap then return "Waiting for a server list" end
    local sec=math.max(0,math.floor(GetTime()-snap.at))
    return string.format("Last list   %dm %02ds ago",math.floor(sec/60),sec%60)
end
local due,limit,waiting,manual,misses=0,0,nil,false,0
local function requestList(user)
    local now=GetTime()
    if now<limit then
        if user then say("Refresh available in "..math.ceil(limit-now).."s.") end
        return
    end
    local me=UnitName("player")
    if not me or me=="" then return end
    limit,due=now+30,now+db.interval
    waiting,manual=now,user
    local service=EbonAPI and EbonAPI.Ebonhold
    local ok,result
    if service and type(service.RequestPortals)=="function" then
        ok,result=pcall(service.RequestPortals)
    elseif SendAddonMessage then
        ok,result=pcall(SendAddonMessage,"AAM0x9","1294","WHISPER",me)
    end
    if not ok or result==false then
        waiting=nil
        due=now+300
        if user or db.debug then say("Could not request the portal list. Keeping existing pins.") end
    elseif waiting and (user or db.debug) then
        say("Requested a fresh portal list. Waiting for the server.")
    end
end
local function pollList(now)
    if waiting and now-waiting>=12 then
        waiting=nil
        misses=misses+1
        due=now+math.min(300,math.max(db.interval,60*misses))
        if manual or db.debug then say("No fresh list received. Keeping existing pins.") end
    end
    if db.autoRefresh and not waiting and now>=due then requestList(false) end
end
local function takeList(m,list,seq)
    local prev=snapshots[m]
    if prev and prev.seq>=seq then return end
    local ids={}
    if list~="" then
        for word in (list..","):gmatch("([^,]*),") do
            if not word:match("^%d+$") or #word>10 then dropped=dropped+1 return end
            ids[tonumber(word)]=true
        end
    end
    -- A state change received during assembly wins over the older list.
    for id,v in pairs(changed) do
        if v.map==m then
            if v.seq>seq then
                ids[id]=v.open or nil
            elseif ids[id] or v.open or not ((engaged[id] and engaged[id]>GetTime()) or (type(state[id])=="number" and state[id]>GetTime())) then
                state[id],reported[id],engaged[id],changed[id]=nil,nil,nil,nil
            end
        end
    end
    snapshots[m]={seq=seq,at=GetTime(),ids=ids}
    if prev then
        for id in pairs(ids) do
            if not prev.ids[id] then opening(id,m) end
        end
    end
    if db.debug or (waiting and manual) then say("List received. "..availableLine(m)) end
    waiting,misses,due=nil,0,GetTime()+db.interval
end
local function changeState(m,id,secs,seq,sighting)
    local snap=snapshots[m]
    if (snap and seq<snap.seq) or (changed[id] and changed[id].seq>seq) then return end
    local now=GetTime()
    local open=secs==0
    changed[id]={map=m,seq=seq,open=open}
    if snap then
        local fresh=open and not snap.ids[id]
        snap.ids[id]=open or nil
        if fresh and not sighting then opening(id,m) end
    end
    reported[id]=open and now or nil
    if secs==600 or secs==-1 then
        if not engaged[id] or engaged[id]<=now then engaged[id]=now+75 end
    else
        engaged[id]=nil
    end
    state[id]=open and "open" or (secs==-1 and "used" or now+secs)
end
local function server(prefix,payload,kind,sender)
    if prefix~="AAM0x9" or kind~="WHISPER" or sender~=UnitName("player") then return end
    if type(payload)~="string" or payload=="1294" or payload=="1294\t" then return end
    local name=logNames[payload:sub(1,4)]
    if not name then return end
    if db.capture and db.capture.active then record(name,payload) end
    local raw,seq=unpackPortal(payload)
    if not raw then return end
    local op,m,body=raw:match("^(129[4567])\t?(%d+)|(.*)$")
    if not op then dropped=dropped+1 return end
    packets=packets+1
    m=tonumber(m)
    if db.debug then say("Server "..op.." / map "..m) end
    if not next(index) then build() end
    if op=="1294" then
        local list=body:match("^open|(.*)$")
        if list then takeList(m,list,seq) return end
    end
    local function valid(id)
        return index[id] and index[id].map==m
    end
    if op=="1296" or op=="1297" then
        local id=tonumber(body)
        if not valid(id) then unknown=unknown+1 return end
        local now=GetTime()
        if op=="1297" then
            if not usedAt[id] or now-usedAt[id]>5 then db.uses=db.uses+1 end
            usedAt[id]=now
        end
        changeState(m,id,op=="1296" and 0 or -1,seq,true)
        learn(id)
        return
    end
    if body~="" then
        for pair in (body..","):gmatch("([^,]*),") do
            if not pair:match("^%d+:%d+$") then dropped=dropped+1 return end
        end
    end
    -- Legacy full cooldown lists carry no explicit open set.
    if op=="1294" then
        if snapshots[m] and seq<=snapshots[m].seq then return end
        snapshots[m]=nil
        for id,v in pairs(changed) do
            if v.map==m and v.seq<=seq then
                state[id],reported[id],engaged[id],changed[id]=nil,nil,nil,nil
            end
        end
    end
    for s,secs in body:gmatch("(%d+):(%d+)") do
        local id,n=tonumber(s),tonumber(secs)
        if valid(id) or not index[id] then changeState(m,id,n,seq) end
    end
end
local portalTexture="Interface\\AddOns\\DemonicAtlas\\Portal"
-- Label, RGB, relative opacity
local styles={
    {"Available",.28,1,.32,1},
    {"Cooldown",1,.22,.16,.95},
    {"Engaged",1,.87,.10,.95},
    {"Personal",.84,.39,1,.98},
    {"Archived",.17,.85,1,.88},
    {"Possible",.88,.9,1,1},
}
local revision=0
local function opacity(k)
    return db.alpha[k] or (k==6 and db.faint or db.opacity*styles[k][5])
end
local function enabled(k)
    if k==6 then return db.scout end
    return not db.off[k]
end
local function paint(icon,k)
    local s=db.colors[k] or styles[k]
    icon:SetVertexColor(s[2],s[3],s[4])
    icon:SetAlpha(opacity(k)/100)
end
local function status(id,compact)
    local s=state[id]
    if engaged[id] and engaged[id]>GetTime() then
        if compact then return 3 end
        return 3,"Estimated encounter: "..math.ceil(engaged[id]-GetTime()).."s remaining"
    end
    if type(s)=="number" and s>GetTime() then
        if compact then return 2 end
        return 2,"Reported cooldown: "..math.ceil(s-GetTime()).."s"
    end
    if isOpen(id) then return 1,"Last reported open by server" end
    if db.known[id]=="personal" then return 4,"Personally discovered" end
    if db.known[id] then return 5,"Archived location" end
    return 6,"Unconfirmed location"
end
local function bounds()
    local all=ProjectEbonhold and ProjectEbonhold.WorldMapBounds
    local file=GetMapInfo()
    if all and file then return all[file] or all[file:match("^(.-)%d+$") or ""] end
end
local function project(p,b)
    if not b or p.map~=tonumber(b[5]) then return end
    local l,r,t,u=tonumber(b[1]),tonumber(b[2]),tonumber(b[3]),tonumber(b[4])
    if not l or not r or not t or not u or l==r or t==u then return end
    local x,y=(p.y-l)/(r-l),(p.x-t)/(u-t)
    if x>=0 and x<=1 and y>=0 and y<=1 then return x,y end
end
local toast
announce=function(id,kind,coords)
    if not UIParent or not GetZoneText then return end
    if not toast then
        local t=CreateFrame("Frame",nil,UIParent)
        toast=t
        t:SetSize(356,62)
        t:SetPoint("TOP",UIParent,"TOP",0,-145)
        t:SetFrameStrata("TOOLTIP")
        t:EnableMouse(false)
        t:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=13,insets={left=3,right=3,top=3,bottom=3}})
        t:SetBackdropColor(.02,.035,.055,.94)
        t.icon=t:CreateTexture(nil,"ARTWORK")
        t.icon:SetPoint("LEFT",12,0)
        t.icon:SetSize(36,36)
        t.icon:SetTexture(portalTexture)
        t.title=t:CreateFontString(nil,"OVERLAY","GameFontNormal")
        t.title:SetPoint("TOPLEFT",57,-14)
        t.detail=t:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        t.detail:SetPoint("TOPLEFT",57,-34)
        t:SetScript("OnUpdate",function(self,dt)
            self.age=self.age+dt
            if self.age>=3.6 then self:Hide() return end
            self:SetAlpha(math.min(1,self.age*6,(3.6-self.age)*2))
        end)
    end
    local preview=kind=="preview"
    local discovery=kind=="discovery"
    local detail=coords
    if not detail and id and index[id] and not WorldMapFrame:IsShown() then
        local x,y=project(index[id],bounds())
        if x then detail=string.format("%s   %.2f, %.2f",GetZoneText(),x*100,y*100) end
    end
    toast.title:SetText(preview and "Preview   /   Portal opened" or (discovery and "Portal discovered" or "Portal opened nearby"))
    toast.detail:SetText(detail or (preview and "Example location   50.00, 50.00" or "Portal #"..id))
    paint(toast.icon,discovery and 4 or 1)
    if db.sound and PlaySound then PlaySound("MapPing") end
    toast.age=0
    toast:SetAlpha(0)
    toast:Show()
end
-- Only compare consecutive lists for the player's current zone.
-- Collect simultaneous changes before showing one alert at a time.
local alerts,lastAlert={},0
-- Compare the Wrath client map key directly with PortalData. AreaTable
-- names and zero-based WorldMapArea IDs are different namespaces.
local function clientArea()
    if not GetCurrentMapAreaID then return end
    local ok,id=pcall(GetCurrentMapAreaID)
    if ok and tonumber(id) and tonumber(id)>0 then return tonumber(id) end
end
local function inZone(p)
    return not zone.key or p.area==zone.key
end
local function zoneReport()
    if not zone.sites then say("Close the map and wait for your zone position.") return end
    local groups={}
    for _,site in ipairs(zone.sites) do
        local key=index[site.id].area
        if key then groups[key]=(groups[key] or 0)+1 end
    end
    local rows={}
    for key,n in pairs(groups) do table.insert(rows,{key=key,n=n}) end
    table.sort(rows,function(a,b) return a.n>b.n end)
    local top={}
    for i=1,math.min(3,#rows) do top[i]=rows[i].key.." ("..rows[i].n..")" end
    say(zone.name.." / client "..tostring(zone.client or "?").." / using "..tostring(zone.key or "bounds"))
    say("Portal keys in bounds (sites): "..(#top>0 and table.concat(top,", ") or "none"))
    say(zone.summary or "Waiting for list.")
end
opening=function(id,m)
    local p=index[id]
    if not db.openAlerts or db.hidden[id] or not p or mapPending or zone.map~=m or not inZone(p) then return end
    if not zone.baseline or not GetZoneText or zone.name~=GetZoneText() then return end
    local x,y=project(p,zone.bounds)
    if not x then return end
    alerts[id]={area=zone.name,at=GetTime(),text=string.format("%s   %.2f, %.2f",zone.name,x*100,y*100)}
end
local function showAlerts(now)
    for id,a in pairs(alerts) do
        if not db.openAlerts or db.hidden[id] or not isOpen(id) or a.area~=GetZoneText() or now-a.at>20 then
            alerts[id]=nil
        elseif now>=lastAlert and (not toast or not toast:IsShown()) then
            alerts[id]=nil
            lastAlert=now+4
            announce(id,"opening",a.text)
            return
        end
    end
end
local function hide(id)
    if not id or not index[id] then say("Unknown ID.") return end
    db.hidden[id]=true
    say("Hidden #"..id..". Undo with /da restore "..id)
end
StaticPopupDialogs["DEMONIC_ATLAS_HIDE"]={
    text="Hide portal #%s on this account?",button1=YES,button2=NO,
    OnAccept=function(self) hide(self.data) end,
    timeout=0,whileDead=true,hideOnEscape=true
}
-- Only the settings launcher is a minimap button. Portal hit areas live
-- inside a mouse-transparent layer that follows the minimap's own scale.
local miniLayer
local function pin(parent)
    local mini=parent==miniLayer
    local w=CreateFrame(mini and "Frame" or "Button",nil,parent)
    w:SetSize(20,20)
    w:SetFrameLevel(parent:GetFrameLevel()+(mini and 1 or 22))
    if mini then
        w:EnableMouse(true)
        w:Hide()
    else
        w:RegisterForClicks("LeftButtonUp","RightButtonUp")
    end
    w.icon=w:CreateTexture(nil,"ARTWORK")
    w.icon:SetAllPoints(w)
    w.icon:SetTexture(portalTexture)
    local function tooltip(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Demonic Portal #"..self.id)
        GameTooltip:AddLine(self.xy..(self.yards and ("   "..self.yards.." yd") or ""),1,1,1)
        local k,desc=status(self.id)
        local color=db.colors[k] or styles[k]
        GameTooltip:AddLine(desc,color[2],color[3],color[4])
        GameTooltip:AddLine("Right-click to hide",1,.82,0)
        GameTooltip:Show()
    end
    w:SetScript("OnEnter",function(self)
        tooltip(self)
        self.delay=0
        self:SetScript("OnUpdate",function(pin,dt)
            pin.delay=pin.delay+dt
            if pin.delay>.25 and GameTooltip:IsOwned(pin) then pin.delay=0 tooltip(pin) end
        end)
    end)
    w:SetScript("OnLeave",function(self) self:SetScript("OnUpdate",nil) GameTooltip:Hide() end)
    w:SetScript("OnHide",function(self)
        self:SetScript("OnUpdate",nil)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    w:SetScript(mini and "OnMouseUp" or "OnClick",function(self,button)
        if button~="LeftButton" and button~="RightButton" then return end
        if button=="RightButton" then
            local dlg=StaticPopup_Show("DEMONIC_ATLAS_HIDE",tostring(self.id))
            if dlg then dlg.data=self.id end
        else say("#"..self.id.." at "..self.xy) end
    end)
    return w
end
-- Cache the projected zone once. The movement loop only visits local sites.
local outdoors={1400/3,400,1000/3,800/3,200,400/3}
local indoors={300,240,180,120,80,50}
-- Refresh membership and styles on a timer. Only move active pins per frame.
local activeMini=0
local function moveMini(px,py)
    if activeMini==0 then return end
    if not px then px,py=GetPlayerMapPosition("player") end
    if not px or not py or (px==0 and py==0) or zone.bounds~=bounds() then
        for i=1,activeMini do miniPins[i]:Hide() end
        activeMini=0
        elapsedMini=.15
        return
    end
    local angle=zone.rotate and GetPlayerFacing() or 0
    if px==zone.px and py==zone.py and angle==zone.angle then return end
    zone.px,zone.py,zone.angle=px,py,angle
    local c,s=math.cos(angle),math.sin(angle)
    for i=1,activeMini do
        local m=miniPins[i]
        local east=(m.site.x-px)*zone.width
        local north=(py-m.site.y)*zone.height
        local d2=east*east+north*north
        if d2<=zone.range2 then
            m.yards=math.floor(math.sqrt(d2)+.5)
            m:ClearAllPoints()
            m:SetPoint("CENTER",miniLayer,"CENTER",(east*c+north*s)*zone.sx,(north*c-east*s)*zone.sy)
            if not m:IsShown() then m:Show() end
        elseif m:IsShown() then
            m:Hide()
        end
    end
end
local function updateMini()
    if not Minimap then return end
    if not miniLayer then
        miniLayer=CreateFrame("Frame",nil,Minimap)
        miniLayer:SetAllPoints(Minimap)
        miniLayer:SetFrameLevel(Minimap:GetFrameLevel()+20)
        miniLayer:EnableMouse(false)
    end
    local n=0
    if mapPending and not WorldMapFrame:IsShown() and SetMapToCurrentZone then
        SetMapToCurrentZone()
        mapPending=false
    end
    local b=bounds()
    local px,py=GetPlayerMapPosition("player")
    if not b or not px or not py or (px==0 and py==0) or GetCurrentMapZone()<=0 then
        zone={}
    else
        local name=GetZoneText and GetZoneText() or ""
        local client=clientArea()
        if zone.bounds~=b or zone.source~=index or zone.name~=name or zone.client~=client then
            zone={bounds=b,source=index,sites={},map=tonumber(b[5]),name=name,client=client}
            local total,inside=0,0
            for id,p in pairs(index) do
                local x,y=project(p,b)
                if client and p.area==client and p.map==zone.map then
                    total=total+1
                    if x then inside=inside+1 end
                end
                if x then
                    table.insert(zone.sites,{id=id,x=x,y=y,xy=string.format("%.2f, %.2f",x*100,y*100)})
                end
            end
            -- Keep border pins visible. Narrow counts and alerts only for a
            -- matching group whose coordinates fit this map.
            if total>=3 and inside>=total*.9 then zone.key=client end
            for _,site in ipairs(zone.sites) do site.localSite=inZone(index[site.id]) end
        end
        local width,height=math.abs(b[2]-b[1]),math.abs(b[4]-b[3])
        local scale=IsIndoors and IsIndoors() and indoors or outdoors
        local span=scale[Minimap:GetZoom()+1] or scale[1]
        local w,h=Minimap:GetWidth(),Minimap:GetHeight()
        local size=math.min(18,db.size)
        local range=span*math.max(0,.5-(size*.707107+1)/math.max(1,math.min(w,h)))
        zone.rotate=GetCVar("rotateMinimap")=="1"
        zone.width,zone.height=width,height
        if zone.sx~=w/span or zone.sy~=h/span or zone.range2~=range*range then zone.px=nil end
        zone.sx,zone.sy,zone.range2=w/span,h/span,range*range
        local best,nearest,recent=nil,nil,0
        local live=liveMap(tonumber(b[5]))
        for _,site in ipairs(zone.sites) do
            local id=site.id
            local found=db.known[id]
            local style=status(id,true)
            if style==1 and site.localSite then recent=recent+1 end
            local active=style==1 or style==3
            if not db.hidden[id] and (active or (not live and (found or db.scout or style==2))) and enabled(style) then
                local east,north=(site.x-px)*width,(py-site.y)*height
                local d2=east*east+north*north
                if (style==1 or (not live and found)) and (not best or d2<best) then
                    best,nearest=d2,site
                end
                if db.mini and d2<=range*range then
                    n=n+1
                    local m=miniPins[n] or pin(miniLayer)
                    miniPins[n]=m
                    if m.site~=site or n>activeMini then zone.px=nil end
                    m.id,m.xy,m.site=id,site.xy,site
                    if m.size~=size then m:SetSize(size,size) m.size=size end
                    if m.revision~=revision or m.style~=style or m.opacity~=db.opacity or m.faint~=db.faint then
                        paint(m.icon,style)
                        m.revision=revision
                        m.style,m.opacity,m.faint=style,db.opacity,db.faint
                    end
                end
            end
        end
        zone.open=recent
        zone.baseline=snapshots[zone.map]~=nil
        zone.summary=(snapshots[tonumber(b[5])] and "Zone open  " or "Recent sightings (60s)  ")..recent
        zone.distance=nearest and string.format(live and "Nearest open  #%d   %d yd   (%s)" or "Nearest known  #%d   %d yd   (%s)",nearest.id,math.sqrt(best)+.5,nearest.xy) or (live and "No visible open portals in this area" or "No visible discoveries in this zone")
    end
    for i=n+1,activeMini do
        miniPins[i]:Hide()
    end
    activeMini=n
    moveMini(px,py)
end
local function draw()
    if not WorldMapFrame:IsShown() then return end
    local parent,b,n=WorldMapDetailFrame,bounds(),0
    if parent and b and GetCurrentMapZone()>0 then
        local map=tonumber(b[5])
        local live=liveMap(map)
        for id,p in pairs(index) do
            local active=p.map==map and (isOpen(id) or (engaged[id] and engaged[id]>GetTime()))
            if not db.hidden[id] and (active or (not live and (db.all or db.known[id]))) then
                local x,y=project(p,b)
                if x then
                    n=n+1
                    local w=pins[n] or pin(parent)
                    pins[n]=w
                    w.id,w.xy=id,string.format("%.2f, %.2f",x*100,y*100)
                    w:ClearAllPoints()
                    w:SetPoint("CENTER",parent,"TOPLEFT",x*parent:GetWidth(),-y*parent:GetHeight())
                    w:SetSize(db.size,db.size)
                    paint(w.icon,status(id))
                    w:Show()
                end
            end
        end
    end
    for i=n+1,#pins do pins[i]:Hide() end
end

local panel,refresh
local function settings()
    if panel then
        if panel:IsShown() then panel:Hide() return end
    else
        local p=CreateFrame("Frame","DemonicAtlasSettings",UIParent)
        panel=p
        p:SetSize(474,527)
        if UIParent.GetWidth and UIParent:GetWidth() and UIParent:GetHeight() then
            p:SetScale(math.min(1,UIParent:GetWidth()/494,UIParent:GetHeight()/547))
        end
        p:SetPoint("CENTER",UIParent,"CENTER",0,0)
        p:SetFrameStrata("DIALOG")
        p:SetClampedToScreen(true)
        p:SetMovable(true)
        p:EnableMouse(true)
        p:RegisterForDrag("LeftButton")
        p:SetScript("OnDragStart",function(self) self:StartMoving() end)
        p:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
        p:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=23,insets={left=5,right=5,top=5,bottom=5}})
        p:SetBackdropColor(.028,.046,.048,.99)
        p:SetBackdropBorderColor(.94,.73,.39,1)
        table.insert(UISpecialFrames,"DemonicAtlasSettings")
        local close=CreateFrame("Button",nil,p,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-5,-5)
        close:SetScript("OnClick",function() p:Hide() end)
        local parent=p
        local function band(x,y,w,h,r,g,b)
            local t=parent:CreateTexture(nil,"BORDER")
            t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
            t:SetSize(w,h)
            t:SetTexture(r,g,b,1)
            return t
        end
        local function label(x,y,msg,font)
            local t=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
            t:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
            t:SetText(msg)
            return t
        end
        local function button(x,y,w,msg,action)
            local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
            b:SetPoint("TOPLEFT",parent,"TOPLEFT",x,-y)
            b:SetSize(w,23)
            b:SetText(msg)
            b:SetScript("OnClick",action)
            return b
        end
        local function page()
            local q=CreateFrame("Frame",nil,p)
            q:SetAllPoints(p)
            q:Hide()
            return q
        end
        local header=band(10,10,454,65,1,1,1)
        header:SetGradient("HORIZONTAL",.055,.245,.14,.045,.03,.069)
        band(10,75,454,1,.65,.47,.21)
        local sigil=p:CreateTexture(nil,"ARTWORK")
        sigil:SetSize(54,54)
        sigil:SetTexture(portalTexture)
        sigil:SetVertexColor(.65,1,.14)
        sigil:SetPoint("TOPLEFT",18,-15)
        label(84,23,"Demonic Portal Atlas","GameFontNormalLarge")
        label(85,48,"|cffadeda7PROJECT EBONHOLD     /     "..VERSION.."|r","GameFontHighlightSmall")
        local pages={page(),page(),page()}
        local tabs={}
        local function selectTab(k)
            for i,q in ipairs(pages) do
                if k==i then q:Show() tabs[i]:Disable() else q:Hide() tabs[i]:Enable() end
            end
        end
        for i,name in ipairs({"Overview","Markers","Alerts"}) do
            local k=i
            tabs[i]=button(21+(i-1)*145,86,142,name,function() selectTab(k) end)
        end
        local toggles,values,rows={},{},{}
        local function toggle(y,key,title,cmd)
            label(28,y+5,title)
            toggles[key]=button(361,y,83,"",function() SlashCmdList.DEMONICATLAS(cmd or key) end)
        end
        local function repaint()
            revision=revision+1
            updateMini()
            draw()
            refresh()
        end
        local function adjust(y,key,title,step,low,high)
            label(28,y+5,title)
            values[key]=label(360,y+5,"","GameFontNormal")
            local function change(delta)
                db[key]=math.max(low,math.min(high,db[key]+delta))
                if key=="interval" then due=math.max(limit,GetTime()+db.interval) end
                repaint()
            end
            button(315,y,30,"-",function() change(-step) end)
            button(414,y,30,"+",function() change(step) end)
        end
        parent=pages[1]
        band(22,124,430,74,.045,.112,.088)
        band(235,134,1,54,.36,.33,.16)
        local zoneTitle=label(35,137,"CURRENT ZONE","GameFontNormalSmall")
        zoneTitle:SetWidth(190)
        zoneTitle:SetJustifyH("LEFT")
        local continentTitle=label(251,137,"CONTINENT","GameFontNormalSmall")
        local localCount=label(35,160,"","GameFontNormalLarge")
        local globalCount=label(251,160,"","GameFontNormalLarge")
        local nearest=label(28,212,"")
        local last=label(28,237,"","GameFontHighlightSmall")
        button(307,230,138,"Refresh now",function() requestList(true) end)
        band(23,265,428,1,.43,.32,.16)
        toggle(277,"live","Filter to open and engaged portals")
        toggle(308,"mini","Show nearby minimap pins")
        toggle(339,"autoRefresh","Refresh automatically","auto")
        adjust(370,"interval","Refresh interval",30,30,300)
        label(28,408,"The filter applies after a server list arrives.","GameFontHighlightSmall")
        band(23,439,428,1,.43,.32,.16)
        local stats=label(28,455,"","GameFontNormal")
        label(28,482,"Right-click a pin to hide it. Use /da restore ID to undo.","GameFontHighlightSmall")
        parent=pages[2]
        label(29,125,"Category","GameFontNormalSmall")
        label(169,125,"Color","GameFontNormalSmall")
        label(265,125,"Opacity","GameFontNormalSmall")
        label(378,125,"Minimap","GameFontNormalSmall")
        local function choose(k)
            local picker=ColorPickerFrame
            if picker:IsShown() then return end
            local old=db.colors[k]
            local color=old or styles[k]
            picker.hasOpacity=false
            picker.opacityFunc=nil
            picker.func=nil
            picker.cancelFunc=nil
            picker:SetColorRGB(color[2],color[3],color[4])
            picker.func=function()
                local r,g,b=picker:GetColorRGB()
                db.colors[k]={styles[k][1],r,g,b}
                repaint()
            end
            picker.cancelFunc=function() db.colors[k]=old repaint() end
            picker:Show()
        end
        local function row(k)
            local y=148+(k-1)*32
            if k%2==1 then band(22,y-3,430,29,.055,.10,.082) end
            local r={}
            rows[k]=r
            r.icon=parent:CreateTexture(nil,"ARTWORK")
            r.icon:SetTexture(portalTexture)
            r.icon:SetSize(22,22)
            r.icon:SetPoint("TOPLEFT",parent,"TOPLEFT",28,-y)
            label(56,y+5,styles[k][1])
            button(153,y,62,"Edit",function() choose(k) end)
            local function change(delta)
                db.alpha[k]=math.max(10,math.min(100,math.floor(opacity(k)+.5)+delta))
                repaint()
            end
            button(234,y,28,"-",function() change(-5) end)
            r.value=label(274,y+6,"","GameFontNormalSmall")
            button(314,y,28,"+",function() change(5) end)
            r.toggle=button(361,y,83,"",function()
                if k==6 then SlashCmdList.DEMONICATLAS("scout") return end
                db.off[k]=not db.off[k]
                repaint()
            end)
        end
        for k=1,6 do row(k) end
        adjust(351,"size","Portal size",2,12,28)
        toggle(383,"all","Possible sites on the world map")
        label(28,424,"Showing possible sites turns off the server list filter.","GameFontHighlightSmall")
        button(26,462,172,"Reset appearance",function()
            db.colors,db.alpha,db.off={},{},{}
            db.size,db.opacity,db.faint=18,100,45
            repaint()
        end)
        button(240,462,205,"Reset minimap button",function() SlashCmdList.DEMONICATLAS("button") end)
        parent=pages[3]
        label(28,134,"Portal alerts","GameFontNormalLarge")
        toggle(170,"openAlerts","New openings in this zone","alerts")
        toggle(206,"notify","Personal discoveries")
        toggle(242,"sound","Play a ping with alerts")
        button(26,286,150,"Preview alert",function() announce(nil,"preview") end)
        button(240,286,205,"GitHub releases",showReleases)
        band(23,337,428,1,.43,.32,.16)
        toggle(349,"updates","Addon update notices")
        label(28,389,"The first list sets a baseline without playing alerts.")
        label(28,414,"Later openings show the zone and coordinates.")
        label(28,439,"The ping uses your in-game sound settings.")
        label(28,464,"Previewing an alert does not save a location.")
        refresh=function()
            local map=zone.map
            local snap=map and snapshots[map]
            local name=GetZoneText and GetZoneText() or "Current zone"
            zoneTitle:SetText(name)
            continentTitle:SetText(mapNames[map] or (map and "Map "..map or "Continent"))
            localCount:SetText(zone.open and ("|cff9efa77"..zone.open..(snap and " open" or " recent").."|r") or "Waiting")
            globalCount:SetText(snap and ("|cff9efa77"..count(snap.ids).." open|r") or "Waiting")
            nearest:SetText(zone.distance or "Waiting for player coordinates")
            last:SetText(waiting and "Requesting server list..." or ageText(map))
            stats:SetText(count(db.known).." saved locations    /    "..count(db.hidden).." hidden    /    "..db.uses.." use reports")
            for k,r in ipairs(rows) do
                paint(r.icon,k)
                r.value:SetText(math.floor(opacity(k)+.5).."%")
                r.toggle:SetText(enabled(k) and "|cff9efa77On|r" or "Off")
            end
            for key,v in pairs(values) do v:SetText(db[key]..(key=="size" and " px" or " s")) end
            for key,b in pairs(toggles) do b:SetText(db[key] and "|cff9efa77On|r" or "Off") end
        end
        selectTab(1)
    end
    refresh()
    panel:Show()
end
local launcher
local function placeLauncher()
    launcher:ClearAllPoints()
    launcher:SetPoint("CENTER",Minimap,"CENTER",math.cos(db.angle)*(Minimap:GetWidth()/2+5),math.sin(db.angle)*(Minimap:GetHeight()/2+5))
end
local function setupLauncher()
    if not Minimap or launcher then return end
    local b=CreateFrame("Button","DemonicAtlasMinimapButton",Minimap)
    launcher=b
    b:SetSize(32,32)
    b:SetFrameLevel(Minimap:GetFrameLevel()+35)
    local bg=b:CreateTexture(nil,"BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("CENTER")
    bg:SetSize(25,25)
    local icon=b:CreateTexture(nil,"ARTWORK")
    icon:SetTexture(portalTexture)
    icon:SetPoint("CENTER")
    icon:SetSize(24,24)
    icon:SetVertexColor(.65,1,.15)
    local rim=b:CreateTexture(nil,"OVERLAY")
    rim:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    rim:SetSize(54,54)
    rim:SetPoint("TOPLEFT",0,0)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    b:RegisterForClicks("LeftButtonUp","RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip:SetText("Demonic Portal Atlas")
        GameTooltip:AddLine(zone.summary or "Waiting for zone coordinates",1,1,1)
        if zone.distance then GameTooltip:AddLine(zone.distance,.6,1,.75) end
        if zone.map and snapshots[zone.map] then
            GameTooltip:AddLine((mapNames[zone.map] or "Continent").." open  "..count(snapshots[zone.map].ids),.7,1,.6)
        end
        GameTooltip:AddLine(ageText(zone.map),.85,.85,.85)
        GameTooltip:AddLine("Click for settings  /  Drag to move",1,.82,0)
        GameTooltip:AddLine("Right-click to toggle minimap pins",1,.82,0)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    b:SetScript("OnDragStart",function(self)
        GameTooltip:Hide()
        self:SetScript("OnUpdate",function()
            local x,y=GetCursorPosition()
            local cx,cy=Minimap:GetCenter()
            local scale=Minimap:GetEffectiveScale()
            db.angle=math.atan2(y/scale-cy,x/scale-cx)
            placeLauncher()
        end)
    end)
    b:SetScript("OnDragStop",function(self) self:SetScript("OnUpdate",nil) end)
    b:SetScript("OnClick",function(_,button)
        if button=="RightButton" then SlashCmdList.DEMONICATLAS("mini") else settings() end
    end)
    placeLauncher()
    b:Show()
end
SLASH_DEMONICATLAS1="/da"
SLASH_DEMONICATLAS2="/demonicatlas"
SlashCmdList.DEMONICATLAS=function(input)
    if not db then return end
    local cmd,arg=input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    local id=tonumber(arg)
    if cmd=="log" then logCommand(arg) return end
    if cmd=="version" then
        say("Installed v"..VERSION..". "..versionStatus())
        showReleases()
        return
    elseif cmd=="updates" then
        db.updates=not db.updates
        say("Update notices "..(db.updates and "enabled." or "disabled.").." Reload UI to apply to EbonAPI.")
        if db.updates and not handle then connectUpdates() checkVersions() end
    elseif cmd=="refresh" then requestList(true) return
    elseif cmd=="auto" then
        db.autoRefresh=not db.autoRefresh
        if db.autoRefresh then due=math.max(limit,GetTime()) end
        say(db.autoRefresh and "Automatic server refresh enabled." or "Automatic server refresh disabled.")
    elseif cmd=="live" then
        db.live=not db.live
        say(db.live and "Server list filter enabled where available." or "Server list filter disabled.")
    elseif cmd=="mini" or cmd=="scout" then
        db[cmd]=not db[cmd]
        if cmd=="scout" and db.scout and db.live then db.live=false say("Server list filter disabled for scouting.") end
        say((cmd=="mini" and "Minimap portals" or "Possible minimap sites")..(db[cmd] and " enabled." or " disabled."))
    elseif cmd=="button" then
        db.angle=2.48
        if launcher then placeLauncher() launcher:Show() end
    elseif cmd=="" or cmd=="settings" then settings() return
    elseif cmd=="all" then
        db.all=not db.all
        if db.all and db.live then db.live=false say("Server list filter disabled for scouting.") end
        say(db.all and "All definitions shown." or "Possible sites hidden on the world map.")
    elseif cmd=="remove" then hide(id)
    elseif cmd=="restore" and id and db.hidden[id] then
        db.hidden[id]=nil
        say("Restored #"..id)
    elseif cmd=="add" and id and index[id] then
        db.hidden[id]=nil
        learn(id,true)
    elseif cmd=="alerts" or cmd=="sound" then
        local key=cmd=="alerts" and "openAlerts" or "sound"
        db[key]=not db[key]
    elseif cmd=="interval" then
        if not id or id<30 or id>300 or id~=math.floor(id) then say("Use /da interval 30 to 300 seconds.") return end
        db.interval=id
        due=math.max(limit,GetTime()+id)
        say("Refresh interval "..id.."s.")
    elseif cmd=="notify" then
        db.notify=not db.notify
        say("Notifications: "..tostring(db.notify))
    elseif cmd=="debug" then
        db.debug=not db.debug
        say("Debug: "..tostring(db.debug))
    elseif cmd=="reindex" then build() say(count(index).." definitions.")
    elseif cmd=="zone" then zoneReport()
    elseif cmd=="stats" then
        say(count(db.known).." saved locations, "..count(db.hidden).." hidden, "..db.uses.." use reports.")
        say(zone.summary or "Waiting for map position.")
    elseif cmd=="status" or cmd=="diag" then
        say(count(index).." definitions, "..count(db.known).." discoveries, "..count(db.hidden).." hidden.")
        if not next(snapshots) then say("No server list yet. Using regular map settings.") end
        for map in pairs(snapshots) do say(availableLine(map)) end
        if cmd=="diag" then
            say("Auto refresh "..(db.autoRefresh and "on" or "off")..(waiting and ", awaiting list" or ""))
            say(fragments.." fragments, "..assembled.." assembled, "..dropped.." discarded.")
            local b,n=bounds(),0
            for _,p in pairs(index) do if project(p,b) then n=n+1 end end
            say("Map "..tostring(GetMapInfo())..", bounds "..type(b)..", "..n.." definitions in bounds.")
            say(packets.." server packets, "..unknown.." unresolved IDs.")
        end
    else
        say("/da refresh, auto, live, mini, scout, button, stats, zone, version, updates, status, diag, all, add ID, remove ID, restore ID, alerts, sound, interval, log, debug, notify, reindex")
    end
    updateMini()
    if panel and panel:IsShown() then refresh() end
    draw()
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_LOGOUT","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","CHAT_MSG_ADDON","PARTY_MEMBERS_CHANGED","RAID_ROSTER_UPDATE","PLAYER_GUILD_UPDATE"}) do
    f:RegisterEvent(event)
end
f:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then
        DemonicAtlasDB=DemonicAtlasDB or {}
        db=DemonicAtlasDB
        if db.updates==nil then db.updates=true end
        connectUpdates()
        if not handle and RegisterAddonMessagePrefix then RegisterAddonMessagePrefix(prefix) end
        if db.capture and db.capture.active then db.capture.active=false db.capture.reason="reload" end
        db.colors=db.colors or {}
        db.alpha=db.alpha or {}
        db.off=db.off or {}
        db.uses=db.uses or 0
        db.angle=db.angle or 2.48
        if db.autoRefresh==nil then db.autoRefresh=true end
        due=GetTime()+15
        if db.live==nil then db.live=true end
        if db.mini==nil then db.mini=true end
        if db.scout==nil then db.scout=false end
        db.size=db.size or 18
        db.opacity=db.opacity or 100
        db.faint=db.faint or 45
        db.known=db.known or {}
        db.hidden=db.hidden or {}
        if db.sync and LeaveChannelByName and GetChannelName and (GetChannelName("DemonicAtlasEH") or 0)>0 then
            LeaveChannelByName("DemonicAtlasEH")
        end
        db.sync=nil
        if db.openAlerts==nil then db.openAlerts=true end
        if db.sound==nil then db.sound=false end
        db.interval=math.max(30,math.min(300,tonumber(db.interval) or 60))
        if db.notify==nil then db.notify=true end
        build()
        setupLauncher()
        if db.debug then say(VERSION.." loaded. /da for settings") end
    elseif not db then return
    elseif event=="PLAYER_LOGOUT" then record("logout")
    elseif event=="PLAYER_ENTERING_WORLD" then
        checkVersions()
        mapPending=true
        zone,alerts={},{}
        build()
        setupLauncher()
        due=math.max(limit,GetTime()+15)
        for _,snap in pairs(snapshots) do
            if GetTime()-snap.at<5 then due=math.max(due,snap.at+db.interval) end
        end
    elseif event=="ZONE_CHANGED_NEW_AREA" then mapPending=true zone,alerts={},{}
    elseif event=="PLAYER_GUILD_UPDATE" then broadcast("GUILD")
    elseif event=="PARTY_MEMBERS_CHANGED" or event=="RAID_ROSTER_UPDATE" then
        broadcast(member("RAID") and "RAID" or "PARTY")
    elseif event=="CHAT_MSG_ADDON" then
        local key,v,channel,sender=...
        if key==prefix then receiveVersion(v,channel,sender) else server(...) end
    end
end)
f:SetScript("OnUpdate",function(_,dt)
    if not db then return end
    elapsedMini=elapsedMini+dt
    if elapsedMini>=.15 then
        elapsedMini=0
        updateMini()
    elseif activeMini>0 then
        moveMini()
    end
    clock=clock+dt
    if clock<.75 then return end
    clock=0
    expireGroups(GetTime())
    pollList(GetTime())
    if db.capture and db.capture.active and time()>=db.capture.expires then record("timeout") end
    local now=GetTime()
    if not next(index) and now>=retryAt then retryAt=now+10 build() end
    showAlerts(now)
    if panel and panel:IsShown() then refresh() end
    draw()
end)
