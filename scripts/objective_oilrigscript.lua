include "createCorpse.lua"
include "lib_OS.lua"
include "lib_UnitScript.lua"
include "lib_Animation.lua"
include "lib_radiance_emitters.lua"

local TablesOfPiecesGroups = {}
local SIG_SUBANIMATIONS = 2
local Industrial_Floor1 = piece("Industrial_Floor1")
local transportedPipeTravel

function script.HitByWeapon(x, z, weaponDefID, damage) end

oilrigAnimationT = 
    {   func="func", 
         method = oilrigAnimation, 
        arg= {               
                jack1 =  piece("Industrial_Floor1Sub1"),
                jack2 = piece("Industrial_Floor1Sub5"),
                piston1 =  piece("Industrial_Floor1Sub2"),
                piston2 = piece("Industrial_Floor1Sub6"),
                swing1 =  piece("Industrial_Floor1Sub3"),
                swing2 =  piece("Industrial_Floor1Sub7"),
                crank1 =  piece("Industrial_Floor1Sub4"),
                crank2 =  piece("Industrial_Floor1Sub8")                       
            }
    }

center = Industrial_Floor1
function script.Create()
    TablesOfPiecesGroups = getPieceTableByNameGroups(false, true)
    boolIsAboveGround, _,_,_, gh = isPieceAboveGround(unitID, center, 0) 
    if boolIsAboveGround then
        Move(center, 2, gh, 0)
    end
    -- Lamps share the platform mesh: texture-2 red selects only lit texels.
    SetRadiancePiece(center, true, 'material')
    StartThread(oilrigAnimation, oilrigAnimationT.arg, oilrigAnimationT.method)  
    StartThread(drillAnimation)
end

function oilrigAnimation(set, method)  
    SetSignalMask(SIG_SUBANIMATIONS)
    jack1 = set.jack1 
    jack2 = set.jack2      
    piston1 = set.piston1  
    piston2 = set.piston2  
    swing1 = set.swing1    
    swing2 = set.swing2    
    crank1 = set.crank1    
    crank2 = set.crank2    
    Show(jack1)
    Show(jack2)
    Show(piston1)
    Show(piston2)
    Show(swing1)
    Show(swing2)
    Show(crank1)
    Show(crank2)
    Spin(swing1,z_axis, math.rad(360/4),0)
    Spin(crank1,z_axis, math.rad(-360/4),0)
    Spin(swing2,z_axis, math.rad(-360/4),0)
    Spin(crank2,z_axis, math.rad(360/4),0)
    while true do
        Turn(jack2, z_axis, math.rad(-28),math.rad(28)/2)
        Turn(jack1, z_axis, math.rad(28),math.rad(28)/2)
        Move(piston2,y_axis, 22, 5)    
        Move(piston1,y_axis, 22, 5)

        Sleep(2000)
        Turn(jack1, z_axis, math.rad(0),math.rad(28)/2)
        Turn(jack2, z_axis, math.rad(0),math.rad(28)/2)  
        Move(piston1,y_axis, 0, 5)      
        Move(piston2,y_axis, 0, 5)
        Sleep(2000)
    end
end


    ArmAxis = 3
    Slideaxis = z_axis
    function toPipeStorage(boolPick)
        if boolPick then
            Hide(TransportedPipe)
        else
            Show(TransportedPipe)
        end
        WMove(Slide, Slideaxis, -400, 128)
        Turn(RobotArm, ArmAxis, math.rad(150), 2.5)
        WTurn(Rotor, x_axis, math.rad(90),1.0)
        WTurn(RobotArm, ArmAxis, math.rad(179), 2.5)

        if boolPick then
            Move(TransportedPipe,y_axis, transportedPipeTravel, 0)
            Show(TransportedPipe)
            WMove(TransportedPipe,y_axis, 0, 50)            
        else
            WMove(TransportedPipe,y_axis, transportedPipeTravel, 50)
            Hide(TransportedPipe)
        end         
    end

    function clampPipes(index, T)
        return math.min(#T, math.max(index, 1))
    end


    HeadPipe= piece("Pipe1")

    -- One exported pipe is 28.85 world units long, or 95.82 in the
    -- drill's parent space. The transfer arm has an additional bind scale.
    heightOfPipe = 95.82
    transportedPipeTravel = heightOfPipe / 0.165156
    local pipeStringOffset = 0
    function DrillMovement(boolDrillDown, index)
        if boolDrillDown then
            Show(TablesOfPiecesGroups["Pipe"][index])
            Spin(Drill, y_axis, math.rad(42), 0.1)
            WMove(Drill, y_axis, -heightOfPipe, 30)
            StopSpin(Drill, y_axis, 0)
            -- Pipe1 carries the entire nested string and is itself a child
            -- of Drill. Counter the empty carriage's return so installed
            -- pipes stay at their drilled depth while the next is fetched.
            pipeStringOffset = pipeStringOffset - heightOfPipe
            Move(HeadPipe, y_axis, pipeStringOffset, 30)
            WMove(Drill, y_axis, 0, 30)
        else
            -- Lower the empty carriage without pushing the string deeper,
            -- then lift exactly one segment for the handling arm to remove.
            pipeStringOffset = pipeStringOffset + heightOfPipe
            Move(HeadPipe, y_axis, pipeStringOffset, 30)
            WMove(Drill, y_axis, -heightOfPipe, 30)
            Spin(Drill, y_axis, math.rad(-42), 0.1)
            WMove(Drill, y_axis, 0, 30)
            StopSpin(Drill, y_axis, 0)
            Hide(TablesOfPiecesGroups["Pipe"][index])
        end
        WaitForMove(HeadPipe, y_axis)
    end


    function toDrill(boolPlace, index)
        Move(TransportedPipe, y_axis, 0, 0)
        if boolPlace then
            Show(TransportedPipe)
        else
            Hide(TransportedPipe)
        end
        WTurn(RobotArm, ArmAxis, math.rad(150), 2.5)
        Turn(Rotor, x_axis, math.rad(0),1.0)
        Move(Slide, Slideaxis, 0, 128)
        WTurn(RobotArm, ArmAxis, math.rad(0), 2.5)
        if boolPlace then          
            Sleep(500)
            WMove(Slide, Slideaxis, -50, 128)
            Hide(TransportedPipe)
            Show(TablesOfPiecesGroups["Pipe"][index])
            WMove(Drill, y_axis, 0, 30)
            DrillMovement(boolPlace, index)
        else
            DrillMovement(boolPlace, index)
            Show(TransportedPipe)
            WMove(Slide, Slideaxis, -400, 128)           
        end
    end

    doDrill = true
    doRetractPipes = false
    
    function drillDown(index)
        toPipeStorage(doDrill)
        toDrill(doDrill, index)
    end

    function retractDrill(index)
        toDrill(doRetractPipes, index)
        toPipeStorage(doRetractPipes)
    end

boolDrillDown = true
RobotArm = piece("RobotArm")
Rotor = piece("Rotor")
Crane = piece("Crane")
Slide = piece("Slide")
TransportedPipe = piece("TransportedPipe")
Drill = piece("Drill")
function drillAnimation()

    Show(RobotArm)
    Show(Drill)
    Show(Crane)
    Show(Slide)
    Hide(TransportedPipe)
    hideT(TablesOfPiecesGroups["Pipe"])
    Move(Drill, y_axis, 0, 0)
    Move(HeadPipe, y_axis, 0, 0)
    pipeStringOffset = 0
    
    while true do  
        val = math.random(-90, 90)
        Turn(Crane, y_axis , math.rad(val), 0.05)
        if boolDrillDown == true then
            for i = #TablesOfPiecesGroups["Pipe"], 1, -1 do
                drillDown(i)
            end
        else
            for i =1, #TablesOfPiecesGroups["Pipe"] do
                retractDrill(i)                
            end
        end   
        Sleep(25000) 
        boolDrillDown = not boolDrillDown

    end
end

function script.Killed(recentDamage, _)

    -- createCorpseCUnitGeneric(recentDamage)
    return 1
end



function script.StartMoving() end

function script.StopMoving() end

function script.Activate() return 1 end

function script.Deactivate() return 0 end

-- function script.QueryBuildInfo()
-- return center
-- end

-- Spring.SetUnitNanoPieces(unitID, { center })
