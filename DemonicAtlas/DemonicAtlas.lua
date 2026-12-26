-- Demonic Portal Atlas 0.5.1 / Project Ebonhold 3.3.5a
local f = CreateFrame("Frame")
local db, index, state, pins, pending, peers = nil, {}, {}, {}, {}, {}
local channel = "DemonicAtlasEH"
local clock, joinAt, askAt, sendAt, pulseAt, retryAt = 0,0,0,0,0,0
local packets, unknown, received, lastBatch = 0,0,0,-60
local function say(s)
    DEFAULT_CHAT_FRAME:AddMessage("|cffc993ffDemonic Atlas|r "..s)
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
local announce
local reported,usedAt={},{}
local function learn(id,mine,manual)
    if not id or not index[id] or db.hidden[id] then return false end
    local old=db.known[id]
    if mine then
        db.known[id]="personal"
        if old~="personal" then
            if db.sync then pending[id]=true end
            if db.notify then
                say("Discovered portal #"..id)
                if not manual then announce(id,false) end
            end
        end
    elseif not old then
        db.known[id]="community"
    end
    return not old
end
-- Local diagnostics only. Preserve the original portal payload before decoding.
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
    local op,key,i,n,data=raw:match("^(129[45])\t@(%x+)\t(%d+)/(%d+)\t(.*)$")
    if not op then return raw,serial end
    fragments=fragments+1
    i,n=tonumber(i),tonumber(n)
    if n<1 or n>256 or i<1 or i>n or #data>255 then dropped=dropped+1 return end
    local now=GetTime()
    expireGroups(now)
    key=op..":"..key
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
local due,limit,waiting,manual,misses=0,0,nil,false,0
local function requestList(user)
    local now=GetTime()
    if now<limit then
        if user then say("Refresh available in "..math.ceil(limit-now).."s.") end
        return
    end
    local me=UnitName("player")
    if not me or me=="" then return end
    limit,due=now+30,now+60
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
        due=now+math.min(300,60*misses)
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
            else
                state[id],reported[id],engaged[id],changed[id]=nil,nil,nil,nil
            end
        end
    end
    snapshots[m]={seq=seq,at=GetTime(),ids=ids}
    if db.debug or (waiting and manual) then say("List received. "..availableLine(m)) end
    waiting,misses,due=nil,0,GetTime()+60
end
local function changeState(m,id,secs,seq)
    local snap=snapshots[m]
    if (snap and seq<snap.seq) or (changed[id] and changed[id].seq>seq) then return end
    local now=GetTime()
    local open=secs==0
    changed[id]={map=m,seq=seq,open=open}
    if snap then snap.ids[id]=open or nil end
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
        changeState(m,id,op=="1296" and 0 or -1,seq)
        learn(id,true)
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
    {"Community",.17,.85,1,.88},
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
    if db.known[id] then return 5,"Community report" end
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
announce=function(id,community,sender,n,preview)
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
            if self.age>=3.6 or not db.notify then self:Hide() return end
            self:SetAlpha(math.min(1,self.age*6,(3.6-self.age)*2))
        end)
    end
    local p=index[id]
    local x,y=project(p,bounds())
    local detail="Portal #"..id
    if x and not WorldMapFrame:IsShown() and GetCurrentMapZone()>0 then
        detail=string.format("%s   %.2f, %.2f",GetZoneText(),x*100,y*100)
    end
    if community then
        if toast:IsShown() and type(toast.age)=="number" and toast.age<3.6 and toast.personal then return end
        toast.title:SetText("Atlas update from "..sender)
        if n>1 then detail=n.." new locations received" end
    else
        toast.title:SetText(preview and "Preview   /   Portal discovered" or "Portal discovered   #"..id)
    end
    toast.personal=not community
    toast.detail:SetText(detail)
    paint(toast.icon,community and 5 or 4)
    toast.age=0
    toast:SetAlpha(0)
    toast:Show()
end
local function totals()
    local personal,community=0,0
    for _,source in pairs(db.known) do
        if source=="personal" then personal=personal+1 else community=community+1 end
    end
    return personal+community,personal,community
end
local function hide(id)
    if not id or not index[id] then say("Unknown ID.") return end
    db.hidden[id]=true
    pending[id]=nil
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
local zone,miniPins,elapsedMini={}, {}, 0
local mapPending=true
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
        if zone.bounds~=b or zone.source~=index then
            zone={bounds=b,source=index,sites={}}
            for id,p in pairs(index) do
                local x,y=project(p,b)
                if x then
                    table.insert(zone.sites,{id=id,x=x,y=y,xy=string.format("%.2f, %.2f",x*100,y*100)})
                end
            end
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
            if style==1 then recent=recent+1 end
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
        zone.summary=(snapshots[tonumber(b[5])] and "Reported open in map area  " or "Recent sightings (60s)  ")..recent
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

local function room()
    return tonumber((GetChannelName(channel))) or 0
end
local function packet(text,id,name)
    if not db or not db.sync or not text then return end
    local n=room()
    if n<=0 or (tonumber(id)~=n and (name or ""):lower()~=channel:lower()) then return end
    local clean=text:gsub("|[cC]%x%x%x%x%x%x%x%x",""):gsub("|[rR]","")
    local s=clean:match("%f[%w]DA1%s+(.-)%s*$")
    if s and #s<=210 and (s=="HELLO" or s=="H" or s:match("^P [%d,]+$")) then return s end
end
local function receive(text,sender,_,_,_,_,_,id,name)
    if not sender or sender==UnitName("player") then return end
    local s=packet(text,id,name)
    if not s then return end
    local now=GetTime()
    peers[sender]=now
    if s=="HELLO" then
        if now-lastBatch>12 then
            lastBatch=now
            for key in pairs(db.known) do
                if index[key] and not db.hidden[key] then pending[key]=true end
            end
            sendAt=math.max(sendAt,now+1+math.random()*4)
        end
    elseif s~="H" then
        local n,first=0,nil
        for word in s:gmatch("%d+") do
            local key=tonumber(word)
            if index[key] then
                pending[key]=nil
                if learn(key,false) then n=n+1 first=first or key end
            end
        end
        if n>0 then
            received=received+n
            if db.notify then
                say(n.." new portal site(s) from "..sender)
                announce(first,true,sender,n)
            end
        end
    end
end
if ChatFrame_AddMessageEventFilter then
    ChatFrame_AddMessageEventFilter("CHAT_MSG_CHANNEL",function(_,_,text,_,_,_,_,_,_,id,name)
        return packet(text,id,name)~=nil
    end)
end
local function sync(now)
    if not db.sync then return end
    local n=room()
    if n<=0 then
        if now>=joinAt then
            joinAt=now+45
            pcall(JoinChannelByName,channel,nil,DEFAULT_CHAT_FRAME:GetID())
            askAt=0
        end
        return
    end
    if now<sendAt then return end
    local msg
    if now>=askAt then
        msg="HELLO"
        askAt=now+900+math.random()*120
        pulseAt=now+50
    elseif now>=pulseAt then
        msg="H"
        pulseAt=now+50+math.random()*10
    elseif next(pending) then
        local parts,len={},0
        for key in pairs(pending) do
            local token=tostring(key)
            if len+#token+1>190 then break end
            parts[#parts+1]=token
            len=len+#token+1
            pending[key]=nil
        end
        msg="P "..table.concat(parts,",")
    end
    if msg then
        sendAt=now+2
        SendChatMessage("DA1 "..msg,"CHANNEL",nil,n)
    end
end
local panel,refresh
local function settings()
    if panel then
        if panel:IsShown() then panel:Hide() return end
    else
        local p=CreateFrame("Frame","DemonicAtlasSettings",UIParent)
        panel=p
        p:SetSize(692,558)
        if UIParent.GetWidth and UIParent:GetWidth() and UIParent:GetHeight() then
            p:SetScale(math.min(1,UIParent:GetWidth()/710,UIParent:GetHeight()/580))
        end
        p:SetPoint("CENTER",UIParent,"CENTER",0,0)
        p:SetFrameStrata("DIALOG")
        p:SetClampedToScreen(true)
        p:SetMovable(true)
        p:EnableMouse(true)
        p:RegisterForDrag("LeftButton")
        p:SetScript("OnDragStart",function(self) self:StartMoving() end)
        p:SetScript("OnDragStop",function(self) self:StopMovingOrSizing() end)
        p:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",edgeSize=24,insets={left=5,right=5,top=5,bottom=5}})
        p:SetBackdropColor(.025,.038,.058,.98)
        table.insert(UISpecialFrames,"DemonicAtlasSettings")
        local close=CreateFrame("Button",nil,p,"UIPanelCloseButton")
        close:SetPoint("TOPRIGHT",-5,-5)
        close:SetScript("OnClick",function() p:Hide() end)
        local function label(x,y,msg,font)
            local t=p:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
            t:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
            t:SetText(msg)
            return t
        end
        local function button(x,y,w,msg,action)
            local b=CreateFrame("Button",nil,p,"UIPanelButtonTemplate")
            b:SetPoint("TOPLEFT",p,"TOPLEFT",x,-y)
            b:SetSize(w,23)
            b:SetText(msg)
            b:SetScript("OnClick",action)
            return b
        end
        label(22,20,"Demonic Portal Atlas","GameFontNormalLarge")
        local stats=label(22,48,"","GameFontHighlightSmall")
        local samples,values,toggles={},{},{}
        for k,s in ipairs(styles) do
            local x,y=19+((k-1)%3)*107,72+math.floor((k-1)/3)*32
            local icon=p:CreateTexture(nil,"ARTWORK")
            icon:SetTexture(portalTexture)
            icon:SetPoint("CENTER",p,"TOPLEFT",x+13,-y-13)
            samples[k]=icon
            label(x+29,y+7,s[1],"GameFontHighlightSmall")
        end
        local function adjust(y,key,title,step,low,high)
            label(22,y+5,title)
            values[key]=label(233,y+5,"","GameFontNormal")
            local function change(delta)
                db[key]=math.max(low,math.min(high,db[key]+delta))
                refresh()
                draw()
            end
            button(195,y,30,"-",function() change(-step) end)
            button(301,y,30,"+",function() change(step) end)
        end
        adjust(148,"size","Portal size",2,12,28)
        adjust(179,"opacity","Reported opacity",5,15,100)
        adjust(210,"faint","Possible site opacity",5,10,100)
        local function toggle(y,key,title)
            label(22,y+5,title)
            toggles[key]=button(245,y,86,"",function() SlashCmdList.DEMONICATLAS(key) end)
        end
        toggle(250,"all","World map possible sites")
        toggle(280,"notify","Discovery messages")
        toggle(310,"sync","Share with players")
        local connection=label(22,344,"","GameFontHighlightSmall")
        button(21,370,149,"Request peer sites",function()
            if db.sync then askAt=0 say("Updates requested.") else say("Enable sharing first.") end
        end)
        button(181,370,150,"Reset appearance",function()
            db.size,db.opacity,db.faint=18,100,45
            db.colors,db.alpha={},{}
            revision=revision+1
            refresh()
            draw()
        end)
        toggle(401,"mini","Minimap portals")
        toggle(431,"scout","Minimap possible sites")
        local zoneLine=label(22,466,"","GameFontNormal")
        local distance=label(22,486,"","GameFontHighlightSmall")
        label(22,510,"Right-click a map pin to hide it.","GameFontHighlightSmall")
        label(22,528,"Restore a hidden pin with /da restore ID.","GameFontHighlightSmall")
        label(359,22,"Portal statistics","GameFontNormalLarge")
        local breakdown=label(359,50,"","GameFontHighlightSmall")
        local usage=label(359,70,"","GameFontHighlightSmall")
        label(359,97,"Marker appearance","GameFontNormal")
        label(359,120,"Category","GameFontHighlightSmall")
        label(464,120,"Color","GameFontHighlightSmall")
        label(531,120,"Opacity","GameFontHighlightSmall")
        label(615,120,"Minimap","GameFontHighlightSmall")
        local rows={}
        local function repaint()
            revision=revision+1
            updateMini()
            draw()
            refresh()
        end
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
            local y=139+(k-1)*34
            local r={}
            rows[k]=r
            r.icon=p:CreateTexture(nil,"ARTWORK")
            r.icon:SetTexture(portalTexture)
            r.icon:SetSize(21,21)
            r.icon:SetPoint("TOPLEFT",p,"TOPLEFT",355,-y)
            label(379,y+5,styles[k][1],"GameFontHighlightSmall")
            button(456,y,46,"Edit",function() choose(k) end)
            local function change(delta)
                db.alpha[k]=math.max(10,math.min(100,math.floor(opacity(k)+.5)+delta))
                repaint()
            end
            button(508,y,24,"-",function() change(-5) end)
            r.value=label(538,y+6,"","GameFontNormalSmall")
            button(577,y,24,"+",function() change(5) end)
            r.toggle=button(612,y,57,"",function()
                if k==6 then db.scout=not db.scout if db.scout then db.live=false end else db.off[k]=not db.off[k] end
                repaint()
            end)
        end
        for k=1,6 do row(k) end
        label(359,353,"Minimap switches only affect nearby pins.","GameFontHighlightSmall")
        label(359,372,"A category opacity overrides the group setting.","GameFontHighlightSmall")
        button(356,399,147,"Reset categories",function()
            db.colors,db.alpha,db.off,db.scout={},{},{},false
            repaint()
        end)
        button(515,399,155,"Preview alert",function()
            if not db.notify then say("Enable discovery messages to preview.") return end
            local site=zone.sites and zone.sites[1]
            local id=site and site.id or next(index)
            if id then announce(id,false,nil,nil,true) else say("Waiting for portal data.") end
        end)
        label(359,448,"Server list filter","GameFontNormal")
        toggles.live=button(609,443,61,"",function() SlashCmdList.DEMONICATLAS("live") end)
        local serverLine=label(359,475,"","GameFontHighlightSmall")
        button(356,497,147,"Refresh server list",function() requestList(true) end)
        toggles.autoRefresh=button(515,497,155,"",function() SlashCmdList.DEMONICATLAS("auto") end)
        label(359,528,"Automatic refresh checks once a minute.","GameFontHighlightSmall")
        refresh=function()
            local total,personal,community=totals()
            breakdown:SetText(total.." total   /   "..personal.." personal   /   "..community.." community")
            usage:SetText("Use reports since v0.4   "..db.uses)
            for k,r in ipairs(rows) do
                paint(r.icon,k)
                r.value:SetText(math.floor(opacity(k)+.5).."%")
                r.toggle:SetText(enabled(k) and "|cff70ff99On|r" or "Off")
            end
            local b=bounds()
            serverLine:SetText(availableLine(b and tonumber(b[5])))
            zoneLine:SetText(zone.summary or "Waiting for zone coordinates")
            distance:SetText(zone.distance or "")
            stats:SetText(total.." discovered   /   "..count(db.hidden).." hidden   /   "..count(index).." possible")
            for k,icon in ipairs(samples) do
                icon:SetSize(db.size,db.size)
                paint(icon,k)
            end
            for key,v in pairs(values) do v:SetText(db[key]..(key=="size" and " px" or "%")) end
            for key,b in pairs(toggles) do
                b:SetText((key=="autoRefresh" and "Auto refresh  " or "")..(db[key] and "|cff70ff99On|r" or "Off"))
            end
            connection:SetText(not db.sync and "Sharing disabled" or (room()>0 and "Connected" or "Connecting").."   /   "..count(peers).." recent peers   /   "..received.." received")
        end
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
    if cmd=="refresh" then requestList(true) return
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
        learn(id,true,true)
    elseif cmd=="sync" then
        db.sync=not db.sync
        if not db.sync then
            pending,peers={},{}
            if room()>0 then LeaveChannelByName(channel) end
        else
            joinAt,askAt=0,0
        end
        say(db.sync and "Sharing enabled." or "Sharing disabled.")
    elseif cmd=="request" then askAt=0
    elseif cmd=="notify" then
        db.notify=not db.notify
        say("Notifications: "..tostring(db.notify))
    elseif cmd=="debug" then
        db.debug=not db.debug
        say("Debug: "..tostring(db.debug))
    elseif cmd=="reindex" then build() say(count(index).." definitions.")
    elseif cmd=="stats" then
        local total,personal,community=totals()
        say(total.." locations, "..personal.." personal, "..community.." community, "..db.uses.." use reports.")
        say(zone.summary or "Waiting for map position.")
    elseif cmd=="status" or cmd=="diag" then
        say(count(index).." definitions, "..count(db.known).." discoveries, "..count(db.hidden).." hidden.")
        local connection=not db.sync and "off" or (room()>0 and "connected" or "waiting")
        say("Sync "..connection..", "..count(peers).." recent peers, "..received.." received.")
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
        say("/da refresh, auto, live, mini, scout, button, stats, status, diag, all, add ID, remove ID, restore ID, sync, request, log, debug, notify, reindex")
    end
    updateMini()
    if panel and panel:IsShown() then refresh() end
    draw()
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_LOGOUT","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","CHAT_MSG_ADDON","CHAT_MSG_CHANNEL"}) do
    f:RegisterEvent(event)
end
f:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then
        DemonicAtlasDB=DemonicAtlasDB or {}
        db=DemonicAtlasDB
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
        if db.sync==nil then db.sync=true end
        if db.notify==nil then db.notify=true end
        build()
        setupLauncher()
        joinAt=GetTime()+30
        say("0.5.1 loaded. "..count(index).." definitions. /da for settings")
    elseif not db then return
    elseif event=="PLAYER_LOGOUT" then record("logout")
    elseif event=="PLAYER_ENTERING_WORLD" then
        mapPending=true
        build()
        setupLauncher()
        due=math.max(limit,GetTime()+15)
        for _,snap in pairs(snapshots) do
            if GetTime()-snap.at<5 then due=math.max(due,snap.at+60) end
        end
    elseif event=="ZONE_CHANGED_NEW_AREA" then mapPending=true
    elseif event=="CHAT_MSG_ADDON" then server(...)
    elseif event=="CHAT_MSG_CHANNEL" then receive(...) end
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
    for name,t in pairs(peers) do if now-t>130 then peers[name]=nil end end
    sync(now)
    if panel and panel:IsShown() then refresh() end
    draw()
end)
