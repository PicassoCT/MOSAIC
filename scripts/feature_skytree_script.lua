include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_mosaic.lua"


TablesOfPiecesGroups = {}
function script.HitByWeapon(x, z, weaponDefID, damage) end

Tree = piece("Tree")
function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    x,y,z = Spring.GetUnitPosition(unitID)
   -- echo("{name = \"innerCityDeco_inter5\", x = "..x..", z = "..z..", rot = 0 } ")

    hideAll(unitID)

    Show(Tree)  

    -- LUPS draws raw geometry, so publish exactly the panels shown by this roll.
    local panels = { (showOnePiece(TablesOfPiecesGroups["Add"])) }
    for i=1,10 do
        if randChance(99) then
            local group = randChance(90) and "ForrestPlate" or "ErrorPlate"
            local panel = TablesOfPiecesGroups[group][i]
            if panel then
                Show(panel)
                panels[#panels+1] = panel
            end
        end
    end
    Spring.SetUnitRulesParam(unitID, "skytree_ad_panels", table.concat(panels, ","), {inlos=true})
    Spring.SetUnitAlwaysVisible(unitID, true)
end

function script.Killed(recentDamage, _)
    return 1
end

function script.StartMoving() end

function script.StopMoving() end

function script.Activate() return 1 end

function script.Deactivate() return 0 end
