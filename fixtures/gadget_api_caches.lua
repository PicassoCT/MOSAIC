-- A function-fragment fixture omits the gadget's module preamble. Supply the
-- production API caches referenced by that fragment, retaining explicit mocks
-- already provided under their cached names. Whole-gadget tests need no prefix.
return function(source, fragment)
    local allowed={Spring=true,gl=true,math=true,string=true,table=true}
    local declarations, seen={},{}
    for line in (source..'\n'):gmatch('([^\n]*)\n') do
        line=line:gsub('%-%-.*$',''):gsub('%s*;%s*$','')
        local name,rhs=line:match('^%s*local%s+([%w_]+)%s*=%s*(.-)%s*$')
        if name and fragment:find('%f[%w_]'..name..'%f[^%w_]') then
            local namespace,field=rhs:match('^([%w_]+)%.([%w_]+)$')
            if not namespace then
                local guard,ns,key=rhs:match('^([%w_]+)%s+and%s+([%w_]+)%.([%w_]+)$')
                if guard==ns then namespace,field=ns,key end
            end
            if allowed[namespace] then
                local api=namespace..'.'..field
                assert(not seen[name] or seen[name]==api,'ambiguous fixture cache: '..name)
                if not seen[name] then
                    declarations[#declarations+1]='local '..name..' = '..name..' or ('..namespace..' and '..api..')'
                    seen[name]=api
                end
            end
        end
    end
    return table.concat(declarations,'\n')..'\n'..fragment
end
