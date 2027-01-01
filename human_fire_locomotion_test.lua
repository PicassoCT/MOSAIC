-- Execute the actual aim, movement, state-dispatch and manual-control callbacks.
local paths={'civilianscript.lua','civilianagentscript.lua','operativeassetscript.lua',
    'operativePropagatorScript.lua','operativeInvestigatorScript.lua'}
local function read(path)
    local f=assert(io.open(path));local s=f:read('*a');f:close();return s
end
for _,name in ipairs(paths) do
    local source=read('scripts/'..name)
    local civilian=name:find('civilian',1,true)~=nil
    local frames,lowerStarts,yawWrites=100,0,0
    local played,selected,current
    local threads={}
    local states={aiming='aiming',standing='standing',walking='walking',wounded='wounded',
        coverwalk='coverwalk',slaved='slaved',riding='riding',transported='transported',trolley='trolley',idle='idle'}
    local env=setmetatable({script={},unitID=7,eAnimState=states,bodyConfig={boolArmed=true},
        GG={CivilianUnitInternalLogicActive={},OperativeTurnTable={}},
        GameConfig={civilians={activityStates={started='STARTED'}},game={states={anarchy='anarchy'}}},
        Spring={GetGameFrame=function() return frames end,PlaySoundFile=function() end},
        spGetGameFrame=function() return frames end,manualAimFrame=-math.huge,
        myTeamID=1,gaiaTeamID=0,oldBehaviourState='anarchy',
        SIG_STOP=8,SIG_AIM=16,center=1,Torso=2,UpArm1=3,UpArm2=4,LowArm1=5,LowArm2=6,
        x_axis=1,y_axis=2,z_axis=3,upperBodyPieces={[1]=true,[2]=true,[3]=true},
        manualAimPieces={[1]=true,[2]=true},
        manualAimLocomotionStates={aiming=true,walking=true,standing=true,slaved=true},
        lowerBodyPieces={[8]=8},lowerBodyPiecesNoCenter={[8]=8},
        UpperAnimationState='standing',LowerAnimationState='standing',AimDelay=0,
        lowerBodyAnimations={walking={'walk'},wounded={'limp'},standing={'stand'}},
        Sleep=function(ms) if current then return coroutine.yield(ms) end end,
        WaitForTurns=function() end,Show=function() end,Hide=function() end,reset=function() end,resetT=function() end,
        showFoldLaptop=function() end,showFireArm=function() end,SwayCoatWithTorso=function() end,
        allowTarget=function() return true end,hasHumanShield=function() return false end,
        EmitSfx=function() end,spawnCegAtPiece=function() end,
        spGetUnitPosition=function() return 0,0,0 end,
        randT=function(t) return t[1] end,
        toString=tostring,
        PlayAnimation=function(clip,mask) played={clip,mask} end,
        playMaskedAnimation=function(_,clip,mask) played={clip,mask} end,
        animationStateMachineLower=function() end,animationStateMachineUpper=function() end,
    },{__index=_G})
    env.Turn=function(p,a) if p==env.center and a==env.y_axis then yawWrites=yawWrites+1 end end
    env.WTurn=env.Turn
    env.conditionalFilterOutUpperBodyTable=function() return env.upperBodyPieces end
    env.mergeAnimationMasks=function(a,b)
        local r={};for k,v in pairs(a or {}) do r[k]=v end;for k,v in pairs(b or {}) do r[k]=v end;return r
    end
    local function run(code) setfenv(assert(loadstring(code,name)),env)() end
    local function fn(n)
        local a=assert(source:find('function '..n..'(',1,true),n)
        local b=assert(source:find('\nend',a,true),n)
        run(source:sub(a,b+3))
    end
    env.Signal=function(mask)
        for _,t in ipairs(threads) do if t.mask==mask then t.cancelled=true end end
    end
    env.SetSignalMask=function(mask) if current then current.mask=mask end end
    local function resume(t)
        if t.cancelled or coroutine.status(t.co)=='dead' then return end
        current=t;local ok,err=coroutine.resume(t.co);current=nil;assert(ok,err)
    end
    env.StartThread=function(f,...)
        if f==env.animationStateMachineLower then lowerStarts=lowerStarts+1;return end
        if f==env.animationStateMachineUpper then return end
        if f==env.aimAutoReset then env.boolAiming=true;return end
        -- Audio/recloak threads are unrelated to pose ownership.
        if f==env.visibleAfterWeaponsFireTimer then return end
        local args={...};local t={co=coroutine.create(function() f(unpack(args)) end)}
        threads[#threads+1]=t;resume(t);return t
    end
    env.aimAutoReset=function() end;env.visibleAfterWeaponsFireTimer=function() end
    if civilian then
        fn('getWalkingState')
        run(assert(source:match('(local internalUpperBodyBehaviours.-)function delayedStop')))
    else fn('isManualAimActive');fn('externalAimFunction') end
    fn('deferedOverrideAnimationState');fn('script.StartMoving');fn('delayedStop')
    local function dispatch(u,l,instant,condition,decoupled,upperMask,lowerMask)
        selected={u,l};env.boolDecoupled=decoupled
        if u then env.upperOverrideMask=upperMask end
        if l then env.lowerOverrideMask=lowerMask end
        env.deferedOverrideAnimationState(u,l,instant,condition)
    end
    env.setOverrideAnimationState=dispatch
    local aims=civilian and {'akAimFunction'} or {'pistolAimFunction'}
    if name=='civilianscript.lua' then aims[#aims+1]='rgpAimFunction' end
    if name=='operativeassetscript.lua' then aims[#aims+1]='gunAimFunction';aims[#aims+1]='sniperAimFunction' end
    for _,aim in ipairs(aims) do
        fn(aim)
        env.bodyConfig.boolRPGArmed=aim=='rgpAimFunction'
        env.GG.GlobalGameState='anarchy'
        for _,gait in ipairs(civilian and {'walking','wounded','coverwalk'} or {'walking'}) do
            env.bodyConfig.boolWounded=gait=='wounded';env.bodyConfig.boolCoverWalk=gait=='coverwalk'
            env.boolWalking=false;env.UpperAnimationState='standing';env.LowerAnimationState='standing'
            assert(env[aim](1,0.7,0),'stationary aim denied')
            assert(env.LowerAnimationState=='standing','stationary firing walked in place')
            env.script.StartMoving()
            assert(env.UpperAnimationState=='aiming' and env.LowerAnimationState==gait,'movement lost aim/gait')
            local before=lowerStarts
            assert(env[aim](1,0.7,0))
            assert(env.LowerAnimationState==gait and lowerStarts==before,'aim restarted or froze moving legs')
            local stop=env.StartThread(env.delayedStop)
            env.script.StartMoving();resume(stop)
            assert(stop.cancelled and env.boolWalking,'old stop overrode resumed movement')
            stop=env.StartThread(env.delayedStop)
            for _=1,4 do resume(stop) end
            assert(env.LowerAnimationState=='standing' and env.UpperAnimationState=='aiming','stop lost aiming torso')
        end
    end
    run(assert(source:match('(LowerAnimationStateFunctions%s*=%s*%b{})')))
    env.boolWalking=false;env.AimDelay=0
    for _=1,15 do env.LowerAnimationStateFunctions.aiming() end
    assert(played[1]=='stand','stationary aiming eventually restarted walking')
    env.boolWalking=true;env.LowerAnimationStateFunctions.aiming()
    assert(played[1]=='walk','moving aim did not walk')
    if civilian then
        env.LowerAnimationStateFunctions.wounded()
        assert(played[2]==env.upperBodyPieces,'injury gait overwrote aiming arms')
    else
        env.boolAiming=false;env.UpperAnimationState='aiming'
        env.LowerAnimationStateFunctions.walking()
        assert(played[2]==env.upperBodyPieces,'walk overwrote arms between shots')
        env.externalAimFunction({x=100,y=0,z=100},0.6,true)
        assert(env.upperOverrideMask[env.Torso] and env.lowerOverrideMask[env.Torso],'manual torso masks missing')
        assert(env.upperOverrideMask[env.center] and env.lowerOverrideMask[env.center],'manual center masks missing')
        local upperMask,lowerMask=env.upperOverrideMask,env.lowerOverrideMask
        local before=yawWrites
        for _,aim in ipairs(aims) do assert(env[aim](1,-1.2,0),'manual aim blocked weapon firing') end
        assert(yawWrites==before and env.upperOverrideMask==upperMask,'automatic aim stole manual bearing')
        env.script.StartMoving()
        assert(env.upperOverrideMask==upperMask and env.lowerOverrideMask==lowerMask,'moving cleared manual masks')
        local stop=env.StartThread(env.delayedStop);for _=1,4 do resume(stop) end
        assert(env.LowerAnimationState=='standing' and env.upperOverrideMask==upperMask,'stopping cleared manual pose')
        local fire=name=='operativeassetscript.lua' and 'gunFireFunction' or 'pistolFireFunction'
        if name=='operativeassetscript.lua' then
            env.Spring.GetUnitWeaponVectors=function()return 1,2,3,0,0,1 end
            env.Spring.SpawnCEG=function()end
            run(assert(source:match('(local spGetUnitWeaponVectors = .-function gunFireFunction%b().-\nend)')))
        else
            fn(fire)
        end
        assert(env[fire](1),'manual aim blocked fire callback')
        assert(env.upperOverrideMask==upperMask and yawWrites==before,'firing stole manual bearing')
        -- The real setter must preserve masks if manual aiming starts during a delayed stop.
        fn('setOverrideAnimationState')
        env.setOverrideAnimationState('aiming','standing',true,nil,false)
        assert(env.upperOverrideMask[env.Torso] and env.lowerOverrideMask[env.Torso],'queued stop cleared manual ownership')
        env.setOverrideAnimationState('standing','standing',true,nil,true)
        assert(env.locAnimationstateUpperOverride=='aiming' and env.upperOverrideMask[env.center],
            'a stop queued before manual aim stole the body')
        -- An already-playing clip must honor a newly acquired manual bearing
        -- at its next keyframe, before the queued state change is dispatched.
        local writes={}
        env.axisSign={1,1,1};env.animCmd={turn=function(p) writes[p]=(writes[p] or 0)+1 end}
        env.Animations={probe={{time=0,commands={{p=1,c='turn',a=2,t=1,s=1},
            {p=2,c='turn',a=2,t=1,s=1},{p=8,c='turn',a=1,t=1,s=1}}}}}
        env.MeleeExchanges={select=function(n) return n end,stale=function() return false end}
        fn('PlayAnimation');env.PlayAnimation('probe')
        assert(not writes[1] and not writes[2] and writes[8]==1,'old clip overwrote live manual bearing or froze legs')
        frames=frames+91
        assert(not env.isManualAimActive(),'manual priority never expires')
        env.PlayAnimation('probe')
        assert(writes[1]==1 and writes[2]==1,'expired manual aim still suppressed body animation')
        env.setOverrideAnimationState('aiming','walking',true,nil,false)
        assert(env.upperOverrideMask==nil and env.lowerOverrideMask==nil,'expired manual pose blocked normal aim')
    end
end
print('PASS human firing locomotion: five scripts, rifle/RPG/pistol/gun/sniper, injuries, repeated aim, start/stop races and simultaneous manual aim/fire')
