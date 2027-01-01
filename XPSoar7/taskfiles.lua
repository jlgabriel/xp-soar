-- XP-Soar 7: what is in the tasks folder, and a file's bytes; it only reads, but for the folder itself, which it makes. By Astra, 2026-12-27, for XLua 2 / LuaJIT, with
-- what the first tests on a real Windows asked for: a name Windows itself cannot turn into text is passed over instead of
-- losing the whole list; paths over 260 characters; and errors in words.
-- nav.lua's load_part("taskfiles", XPLMGetSystemPath()).
-- Constructor returns an object. list() -> names or nil,error. read(name) -> bytes or nil,error.
-- Call in a flight loop on request, never in the drawing callback.
local MAX_BYTES, MAX_ENTRIES = 8*1024*1024, 10000
local function valid(n)
    if type(n) ~= "string" or #n < 5 or n:sub(1,1) == "." or n:find("[/\\:%c]") then return false end
    local ext = n:sub(-4):lower()
    return ext == ".cup" or ext == ".pln"
end
local function binary(path, limit)
    local f, err = io.open(path, "rb")
    if not f then return nil, err end
    local bytes, why = f:read(limit+1)
    f:close()
    if not bytes then return nil, why or "empty file" end
    if #bytes > limit then return nil, "file too large" end
    return bytes
end
local function indexed(dir, reason)
    local function names()
        local data, err = binary(dir.."/index.txt", 1024*1024)
        if not data then return nil, reason.." | index.txt: "..tostring(err) end
        local out = {}
        for n in data:gsub("^\239\187\191",""):gmatch("[^\r\n]+") do
            if not valid(n) then return nil, "invalid entry in index.txt" end
            out[#out+1] = n
            if #out > MAX_ENTRIES then return nil,"too many entries" end
        end
        return out
    end
    return names, binary, "index.txt ("..reason..")"
end

local NO_FOLDER = {[2]="there is no folder Output/xp-soar/tasks",[13]="the system does not let the folder be read"} -- ENOENT, EACCES
local function unix(ffi,dir)
    local mac = ffi.os == "OSX"
    assert((mac and (ffi.arch=="arm64" or ffi.arch=="x64")) or
           (ffi.os=="Linux" and ffi.arch=="x64"), "unverified platform")
    -- macOS Intel uses the INODE64 aliases. arm64 only has 64-bit inodes.
    local suffix = mac and ffi.arch=="x64" and "$INODE64" or ""
    local def = [[
        void *xps_opendir(const char *) __asm__("opendirSUFFIX");
        void *xps_readdir(void *) __asm__("readdirSUFFIX");
        int xps_closedir(void *) __asm__("closedir");
        int xps_mkdir(const char *, uint32_t) __asm__("mkdir");
    ]]
    ffi.cdef((def:gsub("SUFFIX", suffix)))
    local open, next_entry, close = ffi.C.xps_opendir, ffi.C.xps_readdir, ffi.C.xps_closedir
    local rec = ffi.typeof(mac and
        "struct { uint64_t ino,off; uint16_t len,namelen; uint8_t kind; char name[1024]; } *" or
        "struct { uint64_t ino,off; uint16_t len; uint8_t kind; char name[256]; } *")
    local offset = mac and 21 or 19
    local function collect(d)
        local out = {}
        for i=1,MAX_ENTRIES+1 do
            ffi.errno(0)
            local p = next_entry(d)
            if p == nil then
                local err = ffi.errno()
                if err ~= 0 then return nil, "readdir "..err end
                return out
            end
            local e = ffi.cast(rec,p)
            if e.len <= offset then return nil,"unsupported directory layout" end
            local n = ffi.string(e.name, math.min(e.len-offset, mac and 1024 or 256)):match("^[^%z]*")
            if valid(n) then
                if e.kind == 0 then return nil,"unknown file type: "..n end
                if e.kind == 8 then out[#out+1] = n end -- DT_REG only
            end
        end
        return nil,"too many directory entries"
    end
    return function()
        local d = open(dir)
        if d == nil then
            local err = ffi.errno()
            return nil,NO_FOLDER[err] or "opendir "..err
        end
        local ok, result, err = pcall(collect,d)
        close(d)
        if not ok then return nil,tostring(result) end
        return result,err
    end, binary, "FFI "..ffi.os.." "..ffi.arch, function(path) ffi.C.xps_mkdir(path,493) end -- 0755
end

local function windows(ffi,dir)
    assert(ffi.arch=="x64","Windows x64 required")
    local bit = require("bit")
    -- Use Unicode for BOTH listing and reading. Only the OS libraries already in the process.
    ffi.cdef[[
        int MultiByteToWideChar(uint32_t,uint32_t,const char*,int,uint16_t*,int);
        int WideCharToMultiByte(uint32_t,uint32_t,const uint16_t*,int,char*,int,const char*,int*);
        void *FindFirstFileW(const uint16_t*,void*);
        int FindNextFileW(void*,void*);
        int FindClose(void*);
        uint32_t GetLastError(void);
        void *CreateFileW(const uint16_t*,uint32_t,uint32_t,void*,uint32_t,uint32_t,void*);
        int ReadFile(void*,void*,uint32_t,uint32_t*,void*);
        int CloseHandle(void*);
        int CreateDirectoryW(const uint16_t*,void*);
    ]]
    local C = ffi.C
    local first,following,done = C.FindFirstFileW,C.FindNextFileW,C.FindClose
    local create,read,close = C.CreateFileW,C.ReadFile,C.CloseHandle
    local to16,to8,code = C.MultiByteToWideChar,C.WideCharToMultiByte,C.GetLastError
    local invalid = ffi.cast("void *",ffi.cast("intptr_t",-1))
    local data = ffi.typeof("struct { uint32_t attr, other[10]; uint16_t name[260], alt[14]; }[1]")
    assert(ffi.sizeof(data)==592)
    local WORDS = {[2]="the file is gone",[3]="there is no folder Output/xp-soar/tasks",[5]="Windows does not let it be read",
        [32]="in use by another program"}
    local function why(what,n) return WORDS[n] or what.." "..n end
    local function wide(path)
        path = path:gsub("/","\\")
        if path:find("^%a:\\") then path = "\\\\?\\"..path end -- else 260 characters at most
        local buf = ffi.new("uint16_t[?]",#path+1)
        assert(to16(65001,8,path,-1,buf,#path+1)>0,"invalid UTF-8 path")
        return buf
    end
    local function collect(h,d)
        local out, buf = {},ffi.new("char[1040]")
        for i=1,MAX_ENTRIES do
            if bit.band(d[0].attr,0x410)==0 then -- skip directories and reparse points
                local size = to8(65001,128,d[0].name,-1,buf,1040,nil,nil)
                local n = size>0 and ffi.string(buf,size-1) -- else half a character: no program could name it to us
                if n and valid(n) then out[#out+1]=n end
            end
            if following(h,d)==0 then
                local err=code()
                if err==18 then return out end -- ERROR_NO_MORE_FILES
                return nil,why("FindNextFileW",err)
            end
        end
        return nil,"too many directory entries"
    end
    local function names()
        local d=ffi.new(data)
        local h=first(wide(dir.."/*"),d)
        if h==invalid then
            local err=code()
            if err==2 then return {} end
            return nil,why("FindFirstFileW",err)
        end
        local ok,result,err=pcall(collect,h,d)
        done(h)
        if not ok then return nil,tostring(result) end
        return result,err
    end
    local function contents(h,limit)
        local buf,count=ffi.new("char[65536]"),ffi.new("uint32_t[1]")
        local chunks,total={},0
        repeat
            if read(h,buf,65536,count,nil)==0 then return nil,"ReadFile "..code() end
            local n=tonumber(count[0])
            if n==0 then break end
            total=total+n
            if total>limit then return nil,"file too large" end
            chunks[#chunks+1]=ffi.string(buf,n)
        until false
        if total==0 then return nil,"empty file" end
        return table.concat(chunks)
    end
    local function bytes(path,limit)
        local h=create(wide(path),0x80000000,1,nil,3,0x80,nil) -- read, share read, open existing
        if h==invalid then return nil,why("CreateFileW",code()) end
        local ok,result,err=pcall(contents,h,limit)
        close(h)
        if not ok then return nil,tostring(result) end
        return result,err
    end
    return names,bytes,"FFI Windows x64 Unicode",function(path) C.CreateDirectoryW(wide(path),nil) end
end

local function native(dir)
    local ffi = require("ffi")
    if ffi.os=="Windows" then return windows(ffi,dir) end
    return unix(ffi,dir)
end
return function(root)
    assert(type(root)=="string" and root~="" and not root:find("%z"),"missing X-Plane path")
    local dir=root:gsub("\\","/"):gsub("/+$","").."/Output/xp-soar/tasks"
    local ok,scan,reader,backend,make=pcall(native,dir)
    if not ok then scan,reader,backend=indexed(dir,tostring(scan)) end
    -- An aircraft published with the instrument in it has no installer to make the folder, where what is kept goes too.
    -- One that is there stays as it is; if it cannot be made, reading it says why
    if ok then pcall(function() make(dir:match("^(.*)/")) make(dir) end) end
    local api={directory=dir,backend=backend}
    local allowed={}
    function api.list()
        local success,names,err=pcall(scan)
        if not success then return nil,tostring(names) end
        if not names then return nil,err end
        local next_set={}
        for _,n in ipairs(names) do
            if next_set[n] then return nil,"duplicate name" end
            next_set[n]=true
        end
        table.sort(names,function(a,b)
            local x,y=a:lower(),b:lower()
            if x==y then return a<b end
            return x<y
        end)
        allowed=next_set
        return names
    end
    function api.read(n)
        if not valid(n) or not allowed[n] then return nil,"not in current catalogue" end
        local success,data,err=pcall(reader,dir.."/"..n,MAX_BYTES)
        if not success then return nil,tostring(data) end
        return data,err
    end
    return api
end
