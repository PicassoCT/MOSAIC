-- Only named calls and their numbered takes, never work files in the folder.
return function(dirList)
    local calls={closed={}, final={}, ["return"]={}, fire={}, hold={}}
    for _,path in ipairs(dirList("sounds/army/border/", "*.ogg")) do
        local key=path:match("^sounds/army/border/(%a+)%d*%.ogg$")
        local takes=calls[key]
        if takes then takes[#takes+1]=path end
    end
    for _,takes in pairs(calls) do table.sort(takes) end
    return calls
end
