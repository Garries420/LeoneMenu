local Transport=require('src.utils.RadioTransport')
local Feed={status='Off'}
local job,started,waitUntil,retry,backoff,lastMessage
local function close()
    Transport.stop(job)
    job=nil;lastMessage=nil
end
function Feed.reset()
    close()
    started,waitUntil,retry,backoff=nil,nil,0,3
    Feed.status='Off'
end
local function parse(text)
    local data=require('dkjson').decode(text)
    if type(data)~='table' or type(data.revision)~='number' or data.revision%1~=0 or data.revision<0 then return end
    if data.revision==0 then return 0 end
    local f=data.frequency
    if type(f)=='string' and #f<=15 and f:match('^%-?%d+$') then return data.revision,tonumber(f) end
end
-- First snapshot has priority over the login MOTD. A heartbeat never issues a command.
function Feed.poll(now)
    if not sampGetCurrentServerName then return end
    if job then
        local state=job.state
        if state.message and lastMessage~=state.message then
            lastMessage=state.message
            local rev,freq=parse(lastMessage)
            if rev then
                waitUntil=nil;backoff=3
                Feed.status=rev==0 and 'Waiting for first change' or 'Live'
                return rev,freq
            end
        end
        local stale=state.seen and os.time()-state.seen>45 or not state.seen and now-started>12
        if stale or Transport.done(job) then
            close()
            retry=now+backoff+math.random(0,3)
            backoff=math.min(backoff*2,120)
            waitUntil=nil
            Feed.status='Reconnecting'
        end
    elseif now>=retry then
        if not Transport.horizon() then
            Feed.status='Outside Horizon Roleplay'
            retry=now+15
            return
        end
        local ok,result=pcall(Transport.start,'live')
        if ok then
            job=result
            if not started then waitUntil=now+5 end
            started=now
            Feed.status='Connecting'
        else
            retry=now+60;Feed.status='Connection unavailable'
        end
    end
    return nil,nil,waitUntil and now<waitUntil
end
Feed.reset()
return Feed
