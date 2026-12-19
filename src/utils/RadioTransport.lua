-- Public read-only live feed. Never follow redirects.
local T={}
function T.horizon()
    if not sampGetCurrentServerName then return true end
    local name=(sampGetCurrentServerName() or ''):lower()
    return name:find('horizon roleplay',1,true)~=nil or name:find('hzgaming.net',1,true)~=nil
end

-- Keep all blocking Windows calls off MoonLoader's render thread.
local function worker(state,action,payload)
    local ffi=require('ffi')
    ffi.cdef[[
        void* __stdcall WinHttpOpen(const unsigned short*,unsigned long,const unsigned short*,const unsigned short*,unsigned long);
        void* __stdcall WinHttpConnect(void*,const unsigned short*,unsigned short,unsigned long);
        void* __stdcall WinHttpOpenRequest(void*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short**,unsigned long);
        int __stdcall WinHttpSetTimeouts(void*,int,int,int,int);
        int __stdcall WinHttpSetOption(void*,unsigned long,void*,unsigned long);
        int __stdcall WinHttpSendRequest(void*,const unsigned short*,unsigned long,const char*,unsigned long,unsigned long,uintptr_t);
        int __stdcall WinHttpReceiveResponse(void*,void*);
        int __stdcall WinHttpQueryHeaders(void*,unsigned long,const unsigned short*,void*,unsigned long*,unsigned long*);
        int __stdcall WinHttpReadData(void*,void*,unsigned long,unsigned long*);
        int __stdcall WinHttpCloseHandle(void*);
        void* __stdcall WinHttpWebSocketCompleteUpgrade(void*,uintptr_t);
        unsigned long __stdcall WinHttpWebSocketReceive(void*,void*,unsigned long,unsigned long*,int*);
        unsigned long __stdcall WinHttpWebSocketShutdown(void*,unsigned short,void*,unsigned long);
    ]]
    local w=ffi.load('winhttp')
    local function wide(s)
        local b=ffi.new('unsigned short[?]',#s+1)
        for i=1,#s do b[i-1]=s:byte(i) end
        return b
    end
    local handles={}
    local function track(h)
        assert(h~=nil)
        handles[#handles+1]=h
        return h
    end
    local ok=pcall(function()
        local live=action=='live'
        local session=track(w.WinHttpOpen(wide('AllianceFreq/1.0'),0,nil,nil,0))
        assert(w.WinHttpSetTimeouts(session,4000,4000,5000,live and 35000 or 6000)~=0)
        local connection=track(w.WinHttpConnect(session,wide('leone.lol'),443,0))
        local req=track(w.WinHttpOpenRequest(connection,wide(payload and 'POST' or 'GET'),
            wide('/frequency/'..action),nil,nil,nil,0x00800000))
        assert(w.WinHttpSetOption(req,88,ffi.new('unsigned long[1]',0),4)~=0) -- redirect policy NEVER
        if live then assert(w.WinHttpSetOption(req,114,nil,0)~=0) end
        local headers='Content-Type: application/json\r\n'
        local len=payload and #payload or 0
        if state.stop then return end
        assert(w.WinHttpSendRequest(req,wide(headers),#headers,payload,len,len,0)~=0)
        assert(w.WinHttpReceiveResponse(req,nil)~=0)
        local code,n=ffi.new('unsigned long[1]'),ffi.new('unsigned long[1]',4)
        assert(w.WinHttpQueryHeaders(req,0x20000013,nil,code,n,nil)~=0)
        state.http=tonumber(code[0])
        local buf=ffi.new('char[4096]')
        if live then
            if code[0]~=101 then return end
            local socket=track(w.WinHttpWebSocketCompleteUpgrade(req,0))
            w.WinHttpCloseHandle(table.remove(handles,3))
            local kind=ffi.new('int[1]')
            local partial=''
            while not state.stop do
                if w.WinHttpWebSocketReceive(socket,buf,4096,n,kind)~=0 then break end
                if kind[0]~=2 and kind[0]~=3 then break end
                partial=partial..ffi.string(buf,n[0])
                if #partial>4096 then break end
                if kind[0]==2 then
                    if partial~='ping' then state.message=partial end
                    state.seen=os.time()
                    partial=''
                end
            end
            w.WinHttpWebSocketShutdown(socket,1000,nil,0)
        else
            local response=''
            repeat
                assert(w.WinHttpReadData(req,buf,4096,n)~=0)
                response=response..ffi.string(buf,n[0])
                assert(#response<=8192)
            until n[0]==0
            state.message=response
        end
    end)
    for i=#handles,1,-1 do w.WinHttpCloseHandle(handles[i]) end
    state.finished=true
    return ok
end
function T.start(action,payload)
    local effil=require('effil')
    local state=effil.table()
    local thread=effil.thread(worker)(state,action,payload)
    return {state=state,thread=thread}
end
function T.done(job)
    if job.state.finished then return true end
    local status=job.thread:status()
    return status=='failed' or status=='completed' or status=='canceled'
end
function T.stop(job)
    if job then job.state.stop=true end
end
return T
