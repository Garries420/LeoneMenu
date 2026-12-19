local ui=require('upmimgui')
local H=require('src.ui.Helpers')
local Rules=require('src.core.Rules')
local Picker=require('src.ui.SkinPicker')
local E={}
local title='Event vesting'
local function copy(items)
    local result={}
    for i,value in ipairs(items) do result[i]=value end
    return result
end
local function key(name) return (name:lower():gsub(' +','_')) end
local function contains(names,name)
    local wanted=key(name)
    for _,other in ipairs(names) do if key(other)==wanted then return true end end
    return false
end
function E.matches(targets,skin,name)
    for _,id in ipairs(targets.skins) do if id==skin then return true end end
    return name~=nil and contains(targets.names,name)
end
function E:show(targets,save)
    self.names=copy(targets.names)
    self.skins=copy(targets.skins)
    self.save=save
    self.open=true
    self.query='';self.error=nil;self.results={};self.search=nil
end
local function suggestions(self,query)
    if query=='' then return {} end
    local now=os.clock()
    if query==self.search and now<self.next_search then return self.results end
    self.search=query;self.next_search=now+0.5
    local names={}
    local ok,own=sampGetPlayerIdByCharHandle(PLAYER_PED)
    for id=0,sampGetMaxPlayerId(false) do
        if not (ok and own==id) and sampIsPlayerConnected(id) then
            local name=sampGetPlayerNickname(id)
            if name and key(name):find(query,1,true) and not contains(self.names,name) then
                names[#names+1]=name
            end
        end
    end
    table.sort(names,function(a,b)
        local x,y=key(a),key(b)
        local i,j=x:find(query,1,true),y:find(query,1,true)
        if i==j then return x<y end
        return i<j
    end)
    self.results=names
    return names
end
local function add(self,name)
    if #name<3 or #name>24 or not name:match('^[%w_%.%[%]%(%)%$@=]+$') then
        self.error='Enter a full player name or choose a suggestion.'
    elseif contains(self.names,name) then self.error='Player already added.'
    else
        self.names[#self.names+1]=name
        self.query='';self.error=nil;self.search=nil
    end
end
local function heading(label,count)
    ui.TextColored(ui.ImVec4(.58,.8,1,1),'%s',label..'   /   '..count)
end
local function players(self)
    heading('Players',#self.names)
    local width=ui.GetContentRegionAvail().x
    self.query=H.input('##event_name',self.query,'Search the tab list',width-68,24)
    ui.SameLine()
    if ui.AnimButton('Add##event',ui.ImVec2(60,0)) then add(self,(Rules.trim(self.query):gsub(' +','_'))) end
    local query=key(Rules.trim(self.query))
    if query~='' then
        local matches=suggestions(self,query)
        ui.BeginChild('suggestions',ui.ImVec2(0,math.min(120,ui.GetContentRegionAvail().y*.5)),true)
        if #matches==0 then ui.TextWrapped('No online matches. Use Add for a full offline name.') end
        for _,name in ipairs(matches) do
            if ui.Selectable(name..'##online',false,ui.SelectableFlags.NoAutoClosePopups) then add(self,name) end
        end
        ui.EndChild()
    end
    ui.Separator()
    if #self.names==0 then ui.TextDisabled('No players selected') end
    for i,name in ipairs(self.names) do
        ui.PushID(i)
        local remove=ui.AnimButton('-##player')
        ui.SameLine();ui.TextUnformatted(name)
        ui.PopID()
        if remove then table.remove(self.names,i);self.search=nil;break end
    end
end
local function skins(self)
    heading('Skins',#self.skins)
    if ui.AnimButton('Choose skins',ui.ImVec2(ui.GetContentRegionAvail().x,0)) then
        Picker:show(self.skins,function(ids) self.skins=ids end)
    end
    ui.Separator()
    if #self.skins==0 then ui.TextDisabled('No skins selected')
    else ui.TextDisabled('Click a skin to remove it.') end
    local cols=math.max(1,math.floor(ui.GetContentRegionAvail().x/94))
    if #self.skins>0 and ui.BeginTable('event_grid',cols) then
        local remove
        for i,id in ipairs(self.skins) do
            ui.TableNextColumn();ui.PushID(id)
            local pos=ui.GetCursorScreenPos()
            local size=ui.ImVec2(80,130)
            local tex=ui.IsRectVisible(size) and Picker:texture(id)
            if ui.InvisibleButton('##event_skin',size) then remove=i end
            local hover=ui.IsItemHovered()
            local draw=ui.GetWindowDrawList()
            local bottom=ui.ImVec2(pos.x+80,pos.y+130)
            local bg=hover and ui.ImVec4(.45,.16,.18,1) or ui.ImVec4(.11,.16,.22,1)
            draw:AddRectFilled(pos,bottom,ui.GetColorU32(bg),6)
            if tex then draw:AddImage(tex,ui.ImVec2(pos.x+10,pos.y),ui.ImVec2(pos.x+70,pos.y+106)) end
            local label='ID '..id
            draw:AddText(ui.ImVec2(pos.x+40-ui.CalcTextSize(label).x/2,pos.y+106),0xFFFFFFFF,label)
            if hover then ui.SetTooltip('Remove skin '..id) end
            ui.PopID()
        end
        ui.EndTable()
        if remove then table.remove(self.skins,remove) end
    end
end
function E:render()
    if self.open then ui.OpenPopup(title);self.open=false end
    if not ui.IsPopupOpen(title) then return end
    local screen=ui.GetIO().DisplaySize
    ui.SetNextWindowSize(ui.ImVec2(math.min(820,screen.x-32),math.min(570,screen.y-40)),ui.Cond.Always)
    if not ui.BeginPopupModal(title,nil,ui.WindowFlags.NoResize) then return end
    ui.TextWrapped('Auto Vest matches any listed player or anyone wearing a selected skin.')
    ui.Separator()
    local space=ui.GetContentRegionAvail()
    local height=math.max(135,space.y-92)
    ui.BeginChild('event_players',ui.ImVec2(math.floor(space.x*.46),height),true)
    players(self);ui.EndChild()
    ui.SameLine()
    ui.BeginChild('event_skins',ui.ImVec2(0,height),true)
    skins(self);ui.EndChild()
    ui.Separator()
    if ui.AnimButton('Save event',ui.ImVec2(145,36)) then
        if self.save({names=self.names,skins=self.skins}) then ui.CloseCurrentPopup()
        else self.error='Could not save event. Try again.' end
    end
    ui.SameLine()
    if ui.AnimButton('Cancel##event',ui.ImVec2(110,36)) then ui.CloseCurrentPopup() end
    if self.error then ui.TextWrapped(self.error)
    elseif #self.names+#self.skins==0 then ui.TextDisabled('An empty list will vest nobody.') end
    Picker:render()
    ui.EndPopup()
end
return E
