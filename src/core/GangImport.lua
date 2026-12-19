-- Count numbered slots for completeness, but display only occupied ones.
local R=require('src.core.Rules')
local shared=require('src.shared')
local G={rows={},visible=false,importing=false,last_request=-300}
function G:refresh()
    local now=os.clock()
    if self.importing or now-self.last_request<6 then return end
    self.capture={started=now,slots={},names={},count=0,max=0}
    self.importing=true;self.last_request=now;self.error=nil
    samp_send_hidden_command('gangs')
end
function G:toggle()
    self.visible=not self.visible
    local now=os.clock()
    if not self.visible or (self.cached_at and now-self.cached_at<300) then return end
    self:refresh()
end
local function finish(timeout)
    local c=G.capture
    G.importing=false;G.capture=nil
    if timeout or c.bad or c.count==0 or c.max~=c.count then
        G.error='Incomplete gang list. Try Refresh again.'
        return
    end
    local rows={}
    for i=1,c.count do
        local row=c.slots[i]
        if not row.vacant then rows[#rows+1]=row end
    end
    G.rows=rows;G.slotCount=c.count;G.cached_at=os.clock()
end
shared.event_handler:register('SERVER_MESSAGE',function(color,text)
    return G.importing and {color,text} or false
end,function(color,text)
    local now=os.clock()
    local c=G.capture
    if now-c.started>6 then finish(true);return end
    text=text:gsub('^%s*%[%d%d:%d%d:%d%d%]%s*','')
    local plain=R.trim(R.strip(text))
    if plain=='Gangs:' then
        if c.header or c.count>0 then c.bad=true end
        c.header=true;return false
    end
    if not plain:match('^%*%s*%d+%.') or not (plain:find('| Leader:',1,true) or plain:match('|%s*Online:')) then return end
    local row=R.gang(text,color)
    c.last=now
    if not row or c.slots[row.id] then c.bad=true;return false end
    c.count=c.count+1;c.max=math.max(c.max,row.id);c.slots[row.id]=row
    if not row.vacant then
        local key=row.name:lower()
        if c.names[key] then c.bad=true end
        c.names[key]=true
    end
    return false
end)
shared.event_handler:register('PED_TICK',function()return G.importing end,function()
    local c=G.capture
    local quiet=G.slotCount and c.count<G.slotCount and 1 or 0.6
    if os.clock()-c.started>6 then finish(true)
    elseif c.last and os.clock()-c.last>=quiet then finish(false) end
end)
shared.event_handler:register('SERVER_CONNECTED',function()return true end,function()
    G.rows={};G.visible=false;G.importing=false;G.last_request=-300
    G.cached_at=nil;G.capture=nil;G.slotCount=nil;G.error=nil
end)
return G
