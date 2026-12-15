-- Native civilian0_western grip poses, fitted against its actual mesh/pivots.
-- Arms, wrists and weapon share the torso's motion, so contact stays fixed
-- during every crouched stride. This preview bank needs no runtime IK job.
local profiles = {
    rifle = {
        turns = {
            UpArm1={3.79151,-1.57436,-3.95625},
            LowArm1={-1.25207,-86.71014,96.52803},
            Hand1={-14.64793,-7.83073,10.09283},
            UpArm2={-29.20714,40.30996,-61.39182},
            LowArm2={-31.39044,44.31167,-70.74680},
            Hand2={-7.71248,-172.66806,148.20603},
        },
        moves = {ak47={-0.18877,-1.07303,-0.23905}},
    },
    molotow = {
        turns = {
            UpArm1={9.86280,5.05966,-9.33926},
            LowArm1={-1.01431,-86.74459,70.48131},
            Hand1={65.78036,6.56936,-61.87808},
            UpArm2={-12.56612,11.72126,-16.05613},
            LowArm2={-16.51005,75.93043,-108.80517},
            Hand2={-2.87282,92.55795,176.79589},
        },
        moves = {molotow={-0.08104,-1.32976,0.11652}},
    },
}
local armNames = {'UpArm1','LowArm1','Hand1','UpArm2','LowArm2','Hand2'}
local mathRad = math.rad
local M = {}
function M.create(pieces,loadout)
    local profile = assert(profiles[loadout],'Unknown civilian cover grip')
    local commands = {}
    for _,name in ipairs(armNames) do
        for axis=1,3 do
            commands[#commands+1] = {c='turn',p=assert(pieces[name]),a=axis,
                t=mathRad(profile.turns[name][axis])}
        end
    end
    for name,offset in pairs(profile.moves) do
        for axis=1,3 do
            commands[#commands+1] = {c='move',p=assert(pieces[name]),a=axis,t=offset[axis]}
        end
    end
    return commands
end
return M
