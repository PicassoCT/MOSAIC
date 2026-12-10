include "createCorpse.lua"
--include "lib_OS.lua"
include "lib_UnitScript.lua"
--include "lib_Animation.lua"
--include "lib_Build.lua"

local TablesOfPiecesGroups = {}

Icon = piece "Icon"

GameConfig = getGameConfig()
local houseTypeTable = getCultureUnitModelTypes(GameConfig.game.culture,
                                                "house", UnitDefs)

function script.Create()
    Spring.SetUnitBlocking(unitID, false, false, false)
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    StartThread(propagandaLoop)
    StartThread(delayedSpinStart)
end

function delayedSpinStart()
    for i = 1, 4 do
        factor = math.random(1, 15)
        Spin(TablesOfPiecesGroups["Propeller"][i], y_axis, factor, -1 * factor)
        randOhm = math.random(250, 2500)
        Sleep(randOhm)
    end
end

function script.Killed(recentDamage, _)
    return 1
end

function propagandaLoop()
    waitTillComplete(unitID)
    Sleep(100)
    local oldSubject, oldAddjective = 1, 1
    index = 0
    
    while true do
        if boolLocalCloaked == false then
            hideT(TablesOfPiecesGroups["Screen"])
            hideT(TablesOfPiecesGroups["ADDJ"])
            hideT(TablesOfPiecesGroups["Subject"])
            ScreenDice = math.random(1, 33)
            AddjDice = math.random(1, 11)
            SubjectDice = math.random(1, 13)

            Show(TablesOfPiecesGroups["Screen"][ScreenDice])
            showCounter = 0
            if oldAddjective ~= AddjDice then
                Show(TablesOfPiecesGroups["ADDJ"][AddjDice])
                showCounter = showCounter + 1
            end

            if oldSubject ~= SubjectDice then
                Show(TablesOfPiecesGroups["Subject"][SubjectDice])
                showCounter = showCounter + 1
            end

            if showCounter ~= 2 then
                Hide(TablesOfPiecesGroups["ADDJ"][AddjDice])
                Hide(TablesOfPiecesGroups["Subject"][SubjectDice])

                Show(TablesOfPiecesGroups["ADDJ"][oldAddjective])
                Show(TablesOfPiecesGroups["Subject"][oldSubject])
            end

            oldAddjective = AddjDice
            oldSubject = SubjectDice
            randSleep = math.random(400, 750)
            Sleep(randSleep)
        end
        Sleep(100)
    end
end

boolLocalCloaked = false
function showHideIcon(boolCloaked)
    boolLocalCloaked = boolCloaked
    if boolCloaked == true then

        hideAll(unitID)
        Show(Icon)
    else
        showAll(unitID)
        Hide(Icon)
    end

end

