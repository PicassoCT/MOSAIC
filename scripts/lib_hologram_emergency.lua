-- Only the city signs with a physical alphabet use this feed. Short separations
-- keep the text moving between notices, including across the end of the reel.
local notices = {
    "LOOK FOR SHELTER",
    "MOVE AWAY FROM WINDOWS",
    "LEAVE THE CITY IF POSSIBLE",
    "KEEP EMERGENCY LANES CLEAR",
    "HELP CHILDREN AND NEIGHBOURS",
    "FOLLOW LOCAL EVACUATION ORDERS",
    "EYE FOR AN EYE GODROD DROP   DUCK AND COVER BENEATH YOUR DESK",
    "FIND THE NEAREST SHELTER",
    "KEEP AWAY FROM FALLEN POWER LINES",
    "TAKE YOUR MEDICINE AND WATER",
    "CHECK ON YOUR NEIGHBOURS",
    "KEEP STAIRWAYS CLEAR",
    "LISTEN FOR THE ALL CLEAR",
    "IF YOUR SHELTER IS FULL   PLEASE FORM A SINGLE FILE UNDER THE NEXT SKY",
}
local feed = table.concat(notices, "     ") .. "     "

return function(groups, normal)
    local width, stepMs = 14, 200
    local speed = sizeSpacingLetter * 1000 / stepMs
    local slots, busy = {}, {}
    local cursor = 1
    -- Start each sign at the beginning of a different practical notice.
    for i = 1, unitID % 6 do cursor = cursor + #notices[i] + 5 end
    hideResetAllLetters()
    reset(textSpinner)
    local function insert(slot, distance)
        local old = slots[slot]
        if old then
            HideReg(old)
            busy[old], slots[slot] = nil, nil
        end
        local ch = feed:sub(cursor, cursor)
        cursor = cursor % #feed + 1
        local pieces = groups[ch]
        if not pieces then return end
        for _, id in ipairs(pieces) do
            if not busy[id] then
                slots[slot], busy[id] = id, true
                -- One continuous engine move per letter, no per-frame Lua animation.
                Move(id, 2, -sizeSpacingLetter * distance, 0)
                Move(id, 2, 0, speed)
                ShowReg(id)
                return
            end
        end
    end
    for i = 1, width do insert(i, i) end
    local head = 1
    while GG.GlobalGameState and GG.GlobalGameState ~= normal do
        Sleep(stepMs)
        if GG.GlobalGameState == normal then break end
        insert(head, width)
        head = head % width + 1
    end
    for id in pairs(busy) do
        HideReg(id)
        Move(id, 2, 0, 0)
    end
end
