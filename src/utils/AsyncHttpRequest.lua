-- Sputnik asynchronous request API, using Windows' certificate-validated HTTPS.
local effil=require('effil')
local A={};A.__index=A
function A:new(method,url,args,timeout,poll_externally,stream)
    local self=setmetatable({resolve=function() end,reject=function() end,finish=function() end,
        started=os.time(),timeout=timeout or 20},A)
    self.task=effil.thread(function(url,stream)
        local ffi=require('ffi')
        ffi.cdef[[
        int __stdcall MultiByteToWideChar(unsigned int,unsigned long,const char*,int,unsigned short*,int);
        void* __stdcall WinHttpOpen(const unsigned short*,unsigned long,const unsigned short*,const unsigned short*,unsigned long);
        void* __stdcall WinHttpConnect(void*,const unsigned short*,unsigned short,unsigned long);
        void* __stdcall WinHttpOpenRequest(void*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short*,const unsigned short**,unsigned long);
        int __stdcall WinHttpSetTimeouts(void*,int,int,int,int);
        int __stdcall WinHttpSendRequest(void*,const unsigned short*,unsigned long,void*,unsigned long,unsigned long,uintptr_t);
        int __stdcall WinHttpReceiveResponse(void*,void*);
        int __stdcall WinHttpQueryHeaders(void*,unsigned long,const unsigned short*,void*,unsigned long*,unsigned long*);
        int __stdcall WinHttpReadData(void*,void*,unsigned long,unsigned long*);
        int __stdcall WinHttpCloseHandle(void*);
        int __stdcall WinHttpSetOption(void*,unsigned long,void*,unsigned long);
        void* __stdcall WinHttpWebSocketCompleteUpgrade(void*,uintptr_t);
        unsigned long __stdcall WinHttpWebSocketReceive(void*,void*,unsigned long,unsigned long*,int*);
        ]]
        local w=ffi.load('winhttp');local k=ffi.load('kernel32')
        local function wide(s) local n=k.MultiByteToWideChar(65001,0,s,#s,nil,0);local b=ffi.new('unsigned short[?]',n+1);k.MultiByteToWideChar(65001,0,s,#s,b,n);return b end
        local host,route=url:match('^https://([^/]+)(/.*)$')
        if not host or host:find('[^%w.%-]') then return false,'Invalid HTTPS URL' end
        local handles={}
        local function close() for i=#handles,1,-1 do w.WinHttpCloseHandle(handles[i]) end end
        local ok,result=pcall(function()
            local session=w.WinHttpOpen(wide('LeoneMenu/1.0'),0,nil,nil,0);assert(session~=nil,'WinHTTP unavailable');handles[#handles+1]=session
            w.WinHttpSetTimeouts(session,5000,5000,10000,10000)
            local conn=w.WinHttpConnect(session,wide(host),443,0);assert(conn~=nil,'Connection failed');handles[#handles+1]=conn
            local req=w.WinHttpOpenRequest(conn,wide('GET'),wide(route),nil,nil,nil,0x00800000);assert(req~=nil,'Request failed');handles[#handles+1]=req
            if stream then
                assert(w.WinHttpSetOption(req,114,nil,0)~=0,'WebSocket upgrade unavailable')
                if stream.stop then return end
            end
            assert(w.WinHttpSendRequest(req,nil,0,nil,0,0,0)~=0,'HTTPS send failed')
            assert(w.WinHttpReceiveResponse(req,nil)~=0,'HTTPS receive failed')
            local status=ffi.new('unsigned long[1]');local size=ffi.new('unsigned long[1]',4)
            assert(w.WinHttpQueryHeaders(req,0x20000013,nil,status,size,nil)~=0,'No HTTP status')
            local buf=ffi.new('char[32768]');local read=ffi.new('unsigned long[1]');local chunks={};local total=0
            if stream then
                assert(status[0]==101,'WebSocket refused')
                local socket=w.WinHttpWebSocketCompleteUpgrade(req,0)
                assert(socket~=nil,'WebSocket upgrade failed')
                w.WinHttpCloseHandle(table.remove(handles))
                handles[#handles+1]=socket
                w.WinHttpSetOption(socket,115,ffi.new('unsigned long[1]',200),4) -- short close timeout
                local kind=ffi.new('int[1]')
                stream.handle:push(tonumber(ffi.cast('uintptr_t',socket)))
                stream.opened=true
                while not stream.stop do
                    if w.WinHttpWebSocketReceive(socket,buf,32768,read,kind)~=0 then break end
                    if kind[0]~=2 and kind[0]~=3 then break end
                    total=total+tonumber(read[0])
                    if total>65536 then break end
                    chunks[#chunks+1]=ffi.string(buf,read[0])
                    if kind[0]==2 then
                        stream.latest=table.concat(chunks)
                        chunks={};total=0
                    end
                end
                return
            end
            repeat
                assert(w.WinHttpReadData(req,buf,32768,read)~=0,'HTTPS read failed')
                total=total+tonumber(read[0]);assert(total<=4194304,'Response exceeds 4 MB')
                chunks[#chunks+1]=ffi.string(buf,read[0])
            until read[0]==0
            return {status_code=tonumber(status[0]),text=table.concat(chunks)}
        end)
        -- Wait for any concurrent shutdown to return the handle before freeing it.
        if stream and stream.opened then stream.handle:pop() end
        close();return ok,result
    end)(url,stream)
    if not poll_externally then
        lua_thread.create(function()
            while not self:poll() do wait(20) end
        end)
    end
    return self
end
function A.watch(url)
    local stream=effil.table()
    stream.handle=effil.channel(1)
    local request=A:new('GET',url,nil,nil,true,stream)
    local last
    return {
        poll=function()
            local status=request.task:status()
            local data=stream.latest
            if data==last then data=nil else last=data end
            return data,status=='completed' or status=='failed' or status=='canceled'
        end,
        stop=function()
            stream.stop=true
            local h=stream.handle:pop(0)
            if not h then return end
            local ffi=require('ffi')
            pcall(ffi.cdef,'unsigned long __stdcall WinHttpWebSocketClose(void*,unsigned short,void*,unsigned long);')
            pcall(function() ffi.load('winhttp').WinHttpWebSocketClose(ffi.cast('void*',h),1000,nil,0) end)
            stream.handle:push(h)
        end
    }
end
function A:poll()
    local task=self.task
    if not task then return true end
    local ok,status=pcall(task.status,task)
    if ok and status=='completed' then
        self.task=nil
        local read,success,response=pcall(task.get,task)
        if read and success then self.resolve(response) else self.reject(tostring(response or success)) end
    elseif not ok or status=='failed' or status=='canceled' or os.time()-self.started>self.timeout then
        self.task=nil
        pcall(task.cancel,task)
        self.reject('HTTPS request failed or timed out')
    else
        return false
    end
    self.finish()
    return true
end
function A:then_(f) self.resolve=f;return self end
function A:catch(f) self.reject=f;return self end
function A:finally(f) self.finish=f;return self end
return A
