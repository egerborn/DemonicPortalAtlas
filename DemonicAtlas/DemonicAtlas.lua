-- Demonic Portal Atlas 0.3.2 / Project Ebonhold 3.3.5a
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
local function learn(id,mine)
    if not id or not index[id] or db.hidden[id] then return false end
    local old=db.known[id]
    if mine then
        db.known[id]="personal"
        if old~="personal" then
            if db.sync then pending[id]=true end
            if db.notify then say("Discovered portal #"..id) end
        end
    elseif not old then
        db.known[id]="community"
    end
    return not old
end
local function server(prefix,payload,kind,sender)
    if prefix~="AAM0x9" or kind~="WHISPER" or sender~=UnitName("player") then return end
    local op,m,body=payload:match("^(129[4567])\t?(%d+)|(.+)$")
    if not op then return end
    packets=packets+1
    m=tonumber(m)
    if db.debug then say("Server "..op.." / map "..m) end
    if not next(index) then build() end
    local function valid(id)
        return index[id] and index[id].map==m
    end
    if op=="1296" or op=="1297" then
        local id=tonumber(body)
        if not valid(id) then unknown=unknown+1 return end
        state[id]=op=="1296" and "seen" or "used"
        learn(id,true)
        return
    end
    if op=="1294" then
        for id in pairs(state) do if valid(id) then state[id]=nil end end
        local list=body:match("^open|(.*)$")
        if list then
            for s in list:gmatch("%d+") do
                local id=tonumber(s)
                if valid(id) then state[id]="open" end
            end
            return
        end
    end
    for s,secs in body:gmatch("(%d+):(%d+)") do
        local id,n=tonumber(s),tonumber(secs)
        if valid(id) then state[id]=n>0 and GetTime()+n or "open" end
    end
end
local portalTexture="Interface\\AddOns\\DemonicAtlas\\Portal"
-- Label, RGB, relative opacity
local styles={
    {"Available",.28,1,.32,1},
    {"Cooldown",1,.22,.16,.95},
    {"Used",1,.61,.12,.76},
    {"Personal",.84,.39,1,.98},
    {"Community",.17,.85,1,.88},
    {"Possible",.88,.9,1,1},
}
local function paint(icon,k)
    local s=styles[k]
    icon:SetVertexColor(s[2],s[3],s[4])
    icon:SetAlpha((k==6 and db.faint or db.opacity*s[5])/100)
end
local function status(id)
    local s=state[id]
    if type(s)=="number" and s>GetTime() then
        return 2,"Reported cooldown: "..math.ceil(s-GetTime()).."s"
    end
    if s=="seen" or s=="open" then return 1,"Last reported available" end
    if s=="used" then return 3,"Previously used" end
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
    w:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Demonic Portal #"..self.id)
        GameTooltip:AddLine(self.xy..(self.yards and ("   "..self.yards.." yd") or ""),1,1,1)
        local k,desc=status(self.id)
        local color=styles[k]
        GameTooltip:AddLine(desc,color[2],color[3],color[4])
        GameTooltip:AddLine("Right-click to hide",1,.82,0)
        GameTooltip:Show()
    end)
    w:SetScript("OnLeave",function() GameTooltip:Hide() end)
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
        local best,nearest,known=nil,nil,0
        for _,site in ipairs(zone.sites) do
            local id=site.id
            local found=db.known[id]
            if found then known=known+1 end
            if not db.hidden[id] and (found or db.scout) then
                local east,north=(site.x-px)*width,(py-site.y)*height
                local d2=east*east+north*north
                if found and (not best or d2<best) then
                    best,nearest=d2,site
                end
                if db.mini and d2<=range*range then
                    n=n+1
                    local m=miniPins[n] or pin(miniLayer)
                    miniPins[n]=m
                    if m.site~=site or n>activeMini then zone.px=nil end
                    m.id,m.xy,m.site=id,site.xy,site
                    if m.size~=size then m:SetSize(size,size) m.size=size end
                    local style=status(id)
                    if m.style~=style or m.opacity~=db.opacity or m.faint~=db.faint then
                        paint(m.icon,style)
                        m.style,m.opacity,m.faint=style,db.opacity,db.faint
                    end
                end
            end
        end
        zone.summary=string.format("Zone  %d / %d discovered",known,#zone.sites)
        zone.distance=nearest and string.format("Nearest known  #%d   %d yd   (%s)",nearest.id,math.sqrt(best)+.5,nearest.xy) or "No visible discoveries in this zone"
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
        for id,p in pairs(index) do
            if not db.hidden[id] and (db.all or db.known[id]) then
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
        local n=0
        for word in s:gmatch("%d+") do
            local key=tonumber(word)
            if index[key] then
                pending[key]=nil
                if learn(key,false) then n=n+1 end
            end
        end
        if n>0 then
            received=received+n
            if db.notify then say(n.." new portal site(s) from "..sender) end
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
        p:SetSize(356,558)
        p:SetPoint("CENTER",UIParent,"CENTER",0,0)
        p:SetFrameStrata("FULLSCREEN_DIALOG")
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
        button(21,370,149,"Request updates",function()
            if db.sync then askAt=0 say("Updates requested.") else say("Enable sharing first.") end
        end)
        button(181,370,150,"Reset appearance",function()
            db.size,db.opacity,db.faint=18,100,45
            refresh()
            draw()
        end)
        toggle(401,"mini","Minimap portals")
        toggle(431,"scout","Minimap possible sites")
        local zoneLine=label(22,466,"","GameFontNormal")
        local distance=label(22,486,"","GameFontHighlightSmall")
        label(22,510,"Right-click a map pin to hide it.","GameFontHighlightSmall")
        label(22,528,"Restore a hidden pin with /da restore ID.","GameFontHighlightSmall")
        refresh=function()
            zoneLine:SetText(zone.summary or "Waiting for zone coordinates")
            distance:SetText(zone.distance or "")
            stats:SetText(count(db.known).." discovered   /   "..count(db.hidden).." hidden   /   "..count(index).." possible")
            for k,icon in ipairs(samples) do
                icon:SetSize(db.size,db.size)
                paint(icon,k)
            end
            for key,v in pairs(values) do v:SetText(db[key]..(key=="size" and " px" or "%")) end
            for key,b in pairs(toggles) do b:SetText(db[key] and "|cff70ff99On|r" or "Off") end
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
    if cmd=="mini" or cmd=="scout" then
        db[cmd]=not db[cmd]
        say((cmd=="mini" and "Minimap portals" or "Possible minimap sites")..(db[cmd] and " enabled." or " disabled."))
    elseif cmd=="button" then
        db.angle=2.48
        if launcher then placeLauncher() launcher:Show() end
    elseif cmd=="" or cmd=="settings" then settings() return
    elseif cmd=="all" then
        db.all=not db.all
        say(db.all and "All definitions shown." or "Discovered sites only.")
    elseif cmd=="remove" then hide(id)
    elseif cmd=="restore" and id and db.hidden[id] then
        db.hidden[id]=nil
        say("Restored #"..id)
    elseif cmd=="add" and id and index[id] then
        db.hidden[id]=nil
        learn(id,true)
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
    elseif cmd=="status" or cmd=="diag" then
        say(count(index).." definitions, "..count(db.known).." discoveries, "..count(db.hidden).." hidden.")
        local connection=not db.sync and "off" or (room()>0 and "connected" or "waiting")
        say("Sync "..connection..", "..count(peers).." recent peers, "..received.." received.")
        if cmd=="diag" then
            local b,n=bounds(),0
            for _,p in pairs(index) do if project(p,b) then n=n+1 end end
            say("Map "..tostring(GetMapInfo())..", bounds "..type(b)..", "..n.." definitions in bounds.")
            say(packets.." server packets, "..unknown.." unresolved IDs.")
        end
    else
        say("/da mini, scout, button, status, diag, all, add ID, remove ID, restore ID, sync, request, debug, notify, reindex")
    end
    updateMini()
    if panel and panel:IsShown() then refresh() end
    draw()
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","ZONE_CHANGED_NEW_AREA","CHAT_MSG_ADDON","CHAT_MSG_CHANNEL"}) do
    f:RegisterEvent(event)
end
f:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then
        DemonicAtlasDB=DemonicAtlasDB or {}
        db=DemonicAtlasDB
        db.angle=db.angle or 2.48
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
        say("0.3.2 loaded. "..count(index).." definitions. /da for settings")
    elseif not db then return
    elseif event=="PLAYER_ENTERING_WORLD" then mapPending=true build() setupLauncher()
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
    local now=GetTime()
    if not next(index) and now>=retryAt then retryAt=now+10 build() end
    for name,t in pairs(peers) do if now-t>130 then peers[name]=nil end end
    sync(now)
    if panel and panel:IsShown() then refresh() end
    draw()
end)
