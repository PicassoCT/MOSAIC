-- Author: Tobi Vollebregt
-- License: GNU General Public License v2

--[[
This class is implemented as a single function returning a table with public
interface methods.  Private data is stored in the function's closure.

Public interface:

local UnitLimitsMgr = CreateUnitLimitMgr(myTeamID)

function UnitLimitsMgr.AllowUnitCreation(unitDefID)
]]--
