-- Demonic Portal Atlas 0.1.0 / Project Ebonhold 3.3.5a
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
local function status(id)
    local s=state[id]
    if type(s)=="number" and s>GetTime() then
        return "Reported cooldown: "..math.ceil(s-GetTime()).."s",1,.22,.18
    end
    if s=="seen" or s=="open" then return "Last reported available",.25,1,.4 end
    if s=="used" then return "Previously used",1,.58,.2 end
    if db.known[id]=="personal" then return "Personally discovered",.82,.35,1 end
    if db.known[id] then return "Community report",.24,.8,1 end
    return "Unconfirmed definition",.7,.7,.7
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
local function pin(parent)
    local w=CreateFrame("Button",nil,parent)
    w:SetSize(20,20)
    w:SetFrameLevel(parent:GetFrameLevel()+22)
    w:RegisterForClicks("LeftButtonUp","RightButtonUp")
    w.edge=w:CreateTexture(nil,"BACKGROUND")
    w.edge:SetAllPoints()
    local icon=w:CreateTexture(nil,"ARTWORK")
    icon:SetPoint("TOPLEFT",2,-2)
    icon:SetPoint("BOTTOMRIGHT",-2,2)
    icon:SetTexture("Interface\\Icons\\Spell_Shadow_PortalToUndercity")
    w:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText("Demonic Portal #"..self.id)
        GameTooltip:AddLine(self.xy,1,1,1)
        GameTooltip:AddLine(status(self.id))
        GameTooltip:AddLine("Right-click to hide",1,.82,0)
        GameTooltip:Show()
    end)
    w:SetScript("OnLeave",function() GameTooltip:Hide() end)
    w:SetScript("OnClick",function(self,button)
        if button=="RightButton" then
            local dlg=StaticPopup_Show("DEMONIC_ATLAS_HIDE",tostring(self.id))
            if dlg then dlg.data=self.id end
        else say("#"..self.id.." at "..self.xy) end
    end)
    return w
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
                    local _,r,g,blue=status(id)
                    w.edge:SetTexture(r,g,blue,1)
                    w:SetAlpha((db.known[id] or state[id]) and 1 or .6)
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
SLASH_DEMONICATLAS1="/da"
SLASH_DEMONICATLAS2="/demonicatlas"
SlashCmdList.DEMONICATLAS=function(input)
    if not db then return end
    local cmd,arg=input:lower():match("^%s*(%S*)%s*(.-)%s*$")
    local id=tonumber(arg)
    if cmd=="all" then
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
        say("/da status, diag, all, add ID, remove ID, restore ID, sync, request, debug, notify, reindex")
    end
    draw()
end
for _,event in ipairs({"PLAYER_LOGIN","PLAYER_ENTERING_WORLD","CHAT_MSG_ADDON","CHAT_MSG_CHANNEL"}) do
    f:RegisterEvent(event)
end
f:SetScript("OnEvent",function(_,event,...)
    if event=="PLAYER_LOGIN" then
        DemonicAtlasDB=DemonicAtlasDB or {}
        db=DemonicAtlasDB
        db.known=db.known or {}
        db.hidden=db.hidden or {}
        if db.sync==nil then db.sync=true end
        if db.notify==nil then db.notify=true end
        build()
        joinAt=GetTime()+30
        say("0.1.0 loaded. "..count(index).." definitions. /da status")
    elseif not db then return
    elseif event=="PLAYER_ENTERING_WORLD" then build()
    elseif event=="CHAT_MSG_ADDON" then server(...)
    elseif event=="CHAT_MSG_CHANNEL" then receive(...) end
end)
f:SetScript("OnUpdate",function(_,dt)
    if not db then return end
    clock=clock+dt
    if clock<.75 then return end
    clock=0
    local now=GetTime()
    if not next(index) and now>=retryAt then retryAt=now+10 build() end
    for name,t in pairs(peers) do if now-t>130 then peers[name]=nil end end
    sync(now)
    draw()
end)
