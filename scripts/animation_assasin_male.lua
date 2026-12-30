deg_90 = math.pi / 2
deg_45 = math.pi / 4
deg_1 = math.pi /180

-- Angles in the exported rig's XYZ order. setupAnimation swaps Y/Z once.
-- Interpolate from the preceding key at 30 Hz, including the looping bank.
local function parachuteKey(time, frames, pose, previous)
    local commands = {}
    local axes = {x_axis, y_axis, z_axis}
    for i, joint in ipairs(pose) do
        for axis = 1, 3 do
            local angle = joint[axis + 1]
            local prior = previous and previous[i][axis + 1]
            if angle ~= prior then
                local speed = prior and math.abs(angle - prior) * deg_1 * 30 / frames or 10
                commands[#commands + 1] = {
                    c = "turn", p = joint[1], a = axes[axis], t = angle * deg_1, s = speed,
                }
            end
        end
    end
    return {time = time, commands = commands}
end

local function parachutePose()
    -- The harness catches hard. Pull one knee high and reach for the risers.
    local catch = {
        {"Torso", -24, -9,  6}, {"Head", 38,  5, -12},
        {"UpArm1", -10,  91,  18}, {"LowArm1", -10,  61,  8},
        {"UpArm2", -15, -73, -15}, {"LowArm2", -12, -62, -6},
        {"UpLeg1", -98,  13,  0}, {"LowLeg1", 122, 0, 0},
        {"UpLeg2", -32, -11,  0}, {"LowLeg2",  66, 0, 0},
    }
    -- Swing through, then settle into a slower pendulum, scanning below.
    local recoil = {
        {"Torso", 14,  8, -5}, {"Head", 10, -5,   9},
        {"UpArm1", -9,  70,  16}, {"LowArm1", -7,  65,  8},
        {"UpArm2", -8, -87, -13}, {"LowArm2", -9, -60, -6},
        {"UpLeg1", -39,  9, 0}, {"LowLeg1", 82, 0, 0},
        {"UpLeg2",   8, -8, 0}, {"LowLeg2", 48, 0, 0},
    }
    local left = {
        {"Torso", -9, -6,  4}, {"Head", 29,  4, -21},
        {"UpArm1", -9,  86,  17}, {"LowArm1", -8,  60,  8},
        {"UpArm2", -9, -71, -14}, {"LowArm2", -8, -64, -6},
        {"UpLeg1", -71, 11, 0}, {"LowLeg1", 89, 0, 0},
        {"UpLeg2", -22, -9, 0}, {"LowLeg2", 37, 0, 0},
    }
    local right = {
        {"Torso", 6,  6, -4}, {"Head", 15, -4,  18},
        {"UpArm1", -9,  72,  17}, {"LowArm1", -8,  64,  8},
        {"UpArm2", -9, -84, -14}, {"LowArm2", -8, -60, -6},
        {"UpLeg1", -47,  8, 0}, {"LowLeg1", 75, 0, 0},
        {"UpLeg2",  -5, -7, 0}, {"LowLeg2", 46, 0, 0},
    }
    return {
        parachuteKey(1,  9, catch),
        parachuteKey(10, 12, recoil, catch),
        parachuteKey(22, 18, left, recoil),
        parachuteKey(40, 24, right, left),
        parachuteKey(64, 24, left, right),
        {time = 88, commands = {}},
    }
end

return {
    ["PARACHUTE_POSE"] = parachutePose(),
    ["FIGHTING"] = {
          {
            ['time'] = 1,
            ['commands'] = {
                {['c']='turn',['p']="Torso", ['a']=z_axis, t= -40*deg_1, ['s']=12.941510},
                
                {['c']='turn',['p']="UpArm1", ['a']=x_axis, rl = deg_45, ru=  deg_1*60, ['s']=22.941510},
                {['c']='turn',['p']="UpArm1", ['a']=y_axis, rl = -deg_45, ru= -deg_45 + deg_1*10, ['s']=22.512869},
                {['c']='turn',['p']="UpArm1", ['a']=z_axis, rl = -33*deg_1, ru= -deg_1*-5, ['s']=22.174944},
                
                {['c']='turn',['p']="LowArm1", ['a']=x_axis, rl = -deg_45, ru=  -deg_1*20, ['s']=22.941510},
                {['c']='turn',['p']="LowArm1", ['a']=y_axis, rl = deg_1*20, ru=  deg_1*30, ['s']=22.512869},
                {['c']='turn',['p']="LowArm1", ['a']=z_axis, rl = deg_1*60, ru=  deg_1*70, ['s']=22.174944},
              

                --fist
                {['c']='turn',['p']="UpArm2", ['a']=x_axis, t= -87*deg_1, ['s']=24.941510},
                {['c']='turn',['p']="UpArm2", ['a']=y_axis, t=0, ['s']=22.512869},
                {['c']='turn',['p']="UpArm2", ['a']=z_axis, t=-60*deg_1, ['s']=2.174944},
                
                {['c']='turn',['p']="LowArm2", ['a']=x_axis, rl = deg_1*-5, ru= deg_1, ['s']=21.941510},
                {['c']='turn',['p']="LowArm2", ['a']=y_axis, rl = deg_1*5, ru=  deg_1*10, ['s']=20.512869},
                {['c']='turn',['p']="LowArm2", ['a']=z_axis, rl = deg_1*-5, ru=  deg_1*0, ['s']=22.174944},
              
            }
        },
        {
            ['time'] = 15,
             ['commands'] = {
               {['c']='turn',['p']="Torso", ['a']=z_axis, t= 40*deg_1, ['s']=12.941510},
                --fist
                {['c']='turn',['p']="UpArm1", ['a']=x_axis, t= -90*deg_1,  ['s']=24.941510},
                {['c']='turn',['p']="UpArm1", ['a']=y_axis, rl = deg_1*5, ru= deg_1*10, ['s']=22.512869},
                {['c']='turn',['p']="UpArm1", ['a']=z_axis, rl = deg_1*5, ru= deg_1*10, ['s']=22.174944},

                {['c']='turn',['p']="LowArm1", ['a']=x_axis, rl = deg_1*-5, ru= deg_1, ['s']=21.941510},
                {['c']='turn',['p']="LowArm1", ['a']=y_axis, rl = deg_1*5, ru=  deg_1*10, ['s']=20.512869},
                {['c']='turn',['p']="LowArm1", ['a']=z_axis, rl = deg_1*-5, ru=  deg_1*0, ['s']=22.174944},
           
                {['c']='turn',['p']="UpArm2", ['a']=x_axis, rl = deg_1*-90, ru=  deg_1*-70, ['s']=21.941510},
                {['c']='turn',['p']="UpArm2", ['a']=y_axis, rl = deg_1*10, ru=  deg_1*20, ['s']=22.512869},
                {['c']='turn',['p']="UpArm2", ['a']=z_axis, rl = deg_1*10, ru=  deg_1*20, ['s']=22.174944},
                
                {['c']='turn',['p']="LowArm2", ['a']=x_axis, rl = deg_1*-70, ru= deg_1*-50, ['s']=21.941510},
                {['c']='turn',['p']="LowArm2", ['a']=y_axis, rl = deg_1*-45, ru=  deg_1*-35, ['s']=20.512869},
                {['c']='turn',['p']="LowArm2", ['a']=z_axis, rl = deg_1*-70, ru=  deg_1*-60, ['s']=22.174944},
                },
         },
        {
            ['time'] = 30,
             ['commands'] = {
               {['c']='turn',['p']="Torso", ['a']=z_axis, t= -40*deg_1, ['s']=12.941510},
                --fist
                {['c']='turn',['p']="UpArm2", ['a']=x_axis, rl= -100 * deg_1, ru = -75*deg_1,  ['s']=24.941510},
                {['c']='turn',['p']="UpArm2", ['a']=y_axis, rl = deg_1, ru= deg_1*15, ['s']=22.512869},
                {['c']='turn',['p']="UpArm2", ['a']=z_axis, rl = deg_1, ru= deg_1*15, ['s']=22.174944},

                {['c']='turn',['p']="LowArm2", ['a']=x_axis, rl = deg_1*-15, ru= deg_1, ['s']=21.941510},
                {['c']='turn',['p']="LowArm2", ['a']=y_axis, rl = deg_1, ru=  deg_1*15, ['s']=20.512869},
                {['c']='turn',['p']="LowArm2", ['a']=z_axis, rl = deg_1*-5, ru=  deg_1*5, ['s']=22.174944},
           
                {['c']='turn',['p']="UpArm1", ['a']=x_axis, rl = deg_1*-90, ru=  deg_1*-70, ['s']=21.941510},
                {['c']='turn',['p']="UpArm1", ['a']=y_axis, rl = deg_1*10, ru=  deg_1*20, ['s']=22.512869},
                {['c']='turn',['p']="UpArm1", ['a']=z_axis, rl = deg_1*10, ru=  deg_1*20, ['s']=22.174944},
                
                {['c']='turn',['p']="LowArm1", ['a']=x_axis, rl = deg_1*-70, ru= deg_1*-50, ['s']=21.941510},
                {['c']='turn',['p']="LowArm1", ['a']=y_axis, rl = deg_1*-45, ru=  deg_1*-35, ['s']=20.512869},
                {['c']='turn',['p']="LowArm1", ['a']=z_axis, rl = deg_1*-70, ru=  deg_1*-60, ['s']=22.174944},
                },
         },
         {
            ['time'] = 45,
            ['commands'] = {
                {['c']='turn',['p']="Torso", ['a']=z_axis, t= 40*deg_1, ['s']=12.941510},
                
                {['c']='turn',['p']="UpArm2", ['a']=x_axis, rl = deg_45, ru=  deg_1*60, ['s']=22.941510},
                {['c']='turn',['p']="UpArm2", ['a']=y_axis, rl = -deg_45, ru= -deg_45 + deg_1*10, ['s']=22.512869},
                {['c']='turn',['p']="UpArm2", ['a']=z_axis, rl = -33*deg_1, ru= -deg_1*-5, ['s']=22.174944},
                
                {['c']='turn',['p']="LowArm2", ['a']=x_axis, rl = -deg_45, ru=  -deg_1*20, ['s']=22.941510},
                {['c']='turn',['p']="LowArm2", ['a']=y_axis, rl = deg_1*20, ru=  deg_1*30, ['s']=22.512869},
                {['c']='turn',['p']="LowArm2", ['a']=z_axis, rl = deg_1*60, ru=  deg_1*70, ['s']=22.174944},
              

                --fist
                {['c']='turn',['p']="UpArm1", ['a']=x_axis, t= -87*deg_1, ['s']=24.941510},
                {['c']='turn',['p']="UpArm1", ['a']=y_axis, t=0, ['s']=22.512869},
                {['c']='turn',['p']="UpArm1", ['a']=z_axis, t= -60*deg_1, ['s']=2.174944},
                
                {['c']='turn',['p']="LowArm1", ['a']=x_axis, rl = deg_1*-5, ru= deg_1, ['s']=21.941510},
                {['c']='turn',['p']="LowArm1", ['a']=y_axis, rl = deg_1*5, ru=  deg_1*10, ['s']=20.512869},
                {['c']='turn',['p']="LowArm1", ['a']=z_axis, rl = deg_1*-5, ru=  deg_1*0, ['s']=22.174944},
              
            }
        },  
        {
        ['time'] = 50,
        ['commands'] = {
        }
        },
    },
    ["FULLBODY_RIDING"] = {
      {
        ['time'] = 1,
        ['commands'] = {
            {['c']='turn',['p']="center", ['a']=x_axis, ['t']=0.947414, ['s']=2.186340},
            {['c']='turn',['p']="Head", ['a']=x_axis, ['t']=-0.601977, ['s']=1.389178},
            {['c']='turn',['p']="LowArm1", ['a']=x_axis, ['t']=-0.841321, ['s']=1.941510},
            {['c']='turn',['p']="LowArm1", ['a']=y_axis, ['t']=-0.222243, ['s']=0.512869},
            {['c']='turn',['p']="LowArm1", ['a']=z_axis, ['t']=0.942476, ['s']=2.174944},
            {['c']='turn',['p']="LowArm2", ['a']=x_axis, ['t']=-0.950410, ['s']=2.193254},
            {['c']='turn',['p']="LowArm2", ['a']=y_axis, ['t']=0.049276, ['s']=0.113715},
            {['c']='turn',['p']="LowArm2", ['a']=z_axis, ['t']=-1.129248, ['s']=2.605958},
            {['c']='turn',['p']="LowLeg1", ['a']=x_axis, ['t']=2.010944, ['s']=4.640641},
            {['c']='turn',['p']="LowLeg2", ['a']=x_axis, ['t']=2.010944, ['s']=4.640641},
            {['c']='turn',['p']="UpArm1", ['a']=x_axis, ['t']=-1.219794, ['s']=2.814910},
            {['c']='turn',['p']="UpArm2", ['a']=x_axis, ['t']=-1.001908, ['s']=2.312096},
            {['c']='turn',['p']="UpLeg1", ['a']=x_axis, ['t']=-1.723455, ['s']=3.977204},
            {['c']='turn',['p']="UpLeg2", ['a']=x_axis, ['t']=-1.723455, ['s']=3.977204},
        }
    },
    {
        ['time'] = 14,
        ['commands'] = {
        }
    },
},
    ["UPBODY_STANDING_PISTOL"] = {
        {

            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 3.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -deg_45,
                    ['s'] = 1.615665
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 3.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -deg_90 - deg_45 * 0.5,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = deg_45,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = deg_90 * 0.5,
                    ['s'] = 1.615665
                },

                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = deg_45,
                    ['s'] = 1.615665
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }

            }
        }
    },
    ["UPBODY_AIM_PISTOL"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = -0.5,
                    ['s'] = 16.15665
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.4,
                    ['s'] = 16.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -deg_45 / 2,
                    ['s'] = 36.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -deg_90,
                    ['s'] = 16.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = deg_90,
                    ['s'] = 36.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 16.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 16.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 16.15665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -3 * deg_45 + deg_45 / 2,
                    ['s'] = 9.29477
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 2.1964
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = 2.5 * deg_45,
                    ['s'] = 42.21870
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1 * deg_90 + deg_45,
                    ['s'] = 73.28537
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 45.6564
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -1 * deg_45 - 0.2,
                    ['s'] = 70.78054
                }

            }
        }
    },
    ["WALKCYCLE_RUNNING"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = -0.034907,
                    ['s'] = 0.261799
                },

                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 0.67402
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.99771
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.5199562
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = x_axis,
                    ['t'] = -0.081532,
                    ['s'] = 0.188139
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = y_axis,
                    ['t'] = 0.004441,
                    ['s'] = 0.007041
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = z_axis,
                    ['t'] = -0.001655,
                    ['s'] = 0.002265
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = -0.338011,
                    ['s'] = 0.690723
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.063962,
                    ['s'] = 0.029047
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.125517,
                    ['s'] = 0.016983
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.916591,
                    ['s'] = 0.285447
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.523640,
                    ['s'] = 0.382075
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.456327,
                    ['s'] = 0.319208
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -0.75,
                    ['s'] = 0.978454
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.75,
                    ['s'] = 1.332592
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -1.750,
                    ['s'] = 0.522145
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.082255,
                    ['s'] = 0.305251
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.012048,
                    ['s'] = 0.004467
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.010295,
                    ['s'] = 0.007160
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 1.768217,
                    ['s'] = 7.945775
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.000881,
                    ['s'] = 0.194981
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.038351,
                    ['s'] = 0.108102
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.150878,
                    ['s'] = 0.358902
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.014680,
                    ['s'] = 0.032226
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.063723,
                    ['s'] = 0.009007
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -1.744037,
                    ['s'] = 2.256671
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 1.077152,
                    ['s'] = 1.509577
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -0.740462,
                    ['s'] = 3.263970
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 1.064529,
                    ['s'] = 2.393872
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.009877,
                    ['s'] = 4.112632
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 1.212061,
                    ['s'] = 0.175365
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.231430,
                    ['s'] = 1.824491
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.002070,
                    ['s'] = 0.048473
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000470,
                    ['s'] = 0.013741
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -1.483661,
                    ['s'] = 2.126740
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.011399,
                    ['s'] = 0.053675
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.003260,
                    ['s'] = 0.033883
                }
            }
        }, {
            ['time'] = 4,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.400654,
                    ['s'] = 3.183989
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.006188,
                    ['s'] = 0.058605
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.003776,
                    ['s'] = 0.065191
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.779883,
                    ['s'] = 9.883336
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.005588,
                    ['s'] = 0.047066
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.011436,
                    ['s'] = 0.269145
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.317284,
                    ['s'] = 0.858539
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.004420,
                    ['s'] = 0.023495
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000806,
                    ['s'] = 0.003361
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -1.271417,
                    ['s'] = 2.122433
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.006043,
                    ['s'] = 0.053559
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000123,
                    ['s'] = 0.033827
                }
            }
        }, {['time'] = 6, ['commands'] = {}}, {
            ['time'] = 7,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 1.349149,
                    ['s'] = 9.484946
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.018539,
                    ['s'] = 0.247268
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.001368,
                    ['s'] = 0.051434
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.474690,
                    ['s'] = 3.051929
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.001593,
                    ['s'] = 0.039944
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.003643,
                    ['s'] = 0.077929
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.252447,
                    ['s'] = 0.507849
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.005373,
                    ['s'] = 0.046535
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.065473,
                    ['s'] = 0.008748
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 1.869554
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.35,
                    ['s'] = 0.136385
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.17,
                    ['s'] = 0.29960
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.093012,
                    ['s'] = 2.242721
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.001631,
                    ['s'] = 0.060512
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.000491,
                    ['s'] = 0.012979
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.958104,
                    ['s'] = 3.133134
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.002870,
                    ['s'] = 0.089134
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.002885,
                    ['s'] = 0.027623
                }
            }
        }, {
            ['time'] = 9,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = 0.034907,
                    ['s'] = 0.149600
                }
            }
        }, {
            ['time'] = 10,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = x_axis,
                    ['t'] = -0.003130,
                    ['s'] = 1.176039
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = y_axis,
                    ['t'] = 0.000641,
                    ['s'] = 0.056993
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = z_axis,
                    ['t'] = -0.000325,
                    ['s'] = 0.019938
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = -0.130794,
                    ['s'] = 0.310825
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.055248,
                    ['s'] = 0.013071
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.130612,
                    ['s'] = 0.007642
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 2.079041,
                    ['s'] = 7.298924
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.034434,
                    ['s'] = 0.158947
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.010326,
                    ['s'] = 0.116932
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.329347,
                    ['s'] = 1.453438
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.001098,
                    ['s'] = 0.026915
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.000441,
                    ['s'] = 0.032025
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.514699,
                    ['s'] = 6.077104
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.015027,
                    ['s'] = 0.133955
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.010203,
                    ['s'] = 0.097114
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.764441,
                    ['s'] = 1.936625
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.008646,
                    ['s'] = 0.057763
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.003157,
                    ['s'] = 0.002719
                }
            }
        }, {
            ['time'] = 11,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -1.744037,
                    ['s'] = 2.256671
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 1.077152,
                    ['s'] = 1.509577
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -0.740462,
                    ['s'] = 3.263970
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 0.064529,
                    ['s'] = 2.393872
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.609877,
                    ['s'] = 4.112632
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.912061,
                    ['s'] = 0.175365
                }
            }
        }, {
            ['time'] = 12,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = x_axis,
                    ['t'] = -0.113843,
                    ['s'] = 0.415175
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = y_axis,
                    ['t'] = 0.009835,
                    ['s'] = 0.034475
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = z_axis,
                    ['t'] = -0.004758,
                    ['s'] = 0.016621
                }
            }
        }, {
            ['time'] = 13,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 1.539443,
                    ['s'] = 5.395979
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.023448,
                    ['s'] = 0.109863
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.000504,
                    ['s'] = 0.098211
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.333047,
                    ['s'] = 0.037002
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.001436,
                    ['s'] = 0.003382
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.000915,
                    ['s'] = 0.004744
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.343001,
                    ['s'] = 8.283019
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.020001,
                    ['s'] = 0.049743
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.031888,
                    ['s'] = 0.216854
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.178405,
                    ['s'] = 9.428462
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.032196,
                    ['s'] = 0.235496
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.010368,
                    ['s'] = 0.135243
                }
            }
        }, {
            ['time'] = 16,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.742473,
                    ['s'] = 7.969708
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.002029,
                    ['s'] = 0.214189
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000803,
                    ['s'] = 0.013077
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.728927,
                    ['s'] = 3.958806
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.005089,
                    ['s'] = 0.065256
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.010056,
                    ['s'] = 0.091406
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.111584,
                    ['s'] = 2.314162
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.020466,
                    ['s'] = 0.004650
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.025522,
                    ['s'] = 0.063659
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.325902,
                    ['s'] = 1.474968
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.034324,
                    ['s'] = 0.021280
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.014225,
                    ['s'] = 0.038570
                }
            }
        }, {
            ['time'] = 18,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -0.75,
                    ['s'] = 0.978454
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.75,
                    ['s'] = 1.332592
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -1.350,
                    ['s'] = 0.522145
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = 0.34,
                    ['s'] = 1.869554
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.35,
                    ['s'] = 0.136385
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.29960
                }
            }
        }, {
            ['time'] = 19,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.223117,
                    ['s'] = 3.895171
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.009867,
                    ['s'] = 0.089218
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.006772,
                    ['s'] = 0.056812
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 1.242091,
                    ['s'] = 3.848724
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.006773,
                    ['s'] = 0.012628
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.024578,
                    ['s'] = 0.108912
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.687378,
                    ['s'] = 3.181545
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.017532,
                    ['s'] = 0.022005
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.014259,
                    ['s'] = 0.084472
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.127869,
                    ['s'] = 1.485248
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.031339,
                    ['s'] = 0.022387
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.009124,
                    ['s'] = 0.038258
                }
            }
        }, {
            ['time'] = 20,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = x_axis,
                    ['t'] = -0.027690,
                    ['s'] = 0.861526
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = y_axis,
                    ['t'] = 0.002076,
                    ['s'] = 0.077587
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = z_axis,
                    ['t'] = -0.000924,
                    ['s'] = 0.038338
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.150878,
                    ['s'] = 0.609419
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.014680,
                    ['s'] = 0.055842
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.063723,
                    ['s'] = 0.010498
                }

            }
        }, {['time'] = 22, ['commands'] = {}}, {
            ['time'] = 23,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = x_axis,
                    ['t'] = -0.025091,
                    ['s'] = 0.011141
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = y_axis,
                    ['t'] = 0.002328,
                    ['s'] = 0.001082
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'backpack',
                    ['a'] = z_axis,
                    ['t'] = -0.000975,
                    ['s'] = 0.000219
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.051730,
                    ['s'] = 0.734513
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.012495,
                    ['s'] = 0.011262
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.011011,
                    ['s'] = 0.018167
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 1.977427,
                    ['s'] = 7.353367
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.003315,
                    ['s'] = 0.100880
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.042662,
                    ['s'] = 0.180843
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.350753,
                    ['s'] = 3.366254
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.012036,
                    ['s'] = 0.054961
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.006804,
                    ['s'] = 0.074556
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.288721,
                    ['s'] = 4.165900
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.022159,
                    ['s'] = 0.091805
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.000842,
                    ['s'] = 0.082820
                }
            }
        }, {['time'] = 24, ['commands'] = {}}, {
            ['time'] = 25,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.079097,
                    ['s'] = 0.430682
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.021125,
                    ['s'] = 0.038671
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.061922,
                    ['s'] = 0.010808
                }
            }
        }, {
            ['time'] = 26,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 2.562794,
                    ['s'] = 4.390253
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.018617,
                    ['s'] = 0.114765
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.049161,
                    ['s'] = 0.048744
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.048981,
                    ['s'] = 2.998004
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.002777,
                    ['s'] = 0.069444
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.000904,
                    ['s'] = 0.044251
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -1.163148,
                    ['s'] = 6.558200
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.003066,
                    ['s'] = 0.189189
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.001392,
                    ['s'] = 0.016751
                }
            }
        }, {['time'] = 27, ['commands'] = {}},
        {['time'] = 30, ['commands'] = {}}

    },
    ["WALKCYCLE_WALK"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 1.615665
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.327249,
                    ['r'] = 47.266
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -2.56,
                    ['s'] = 0.67402
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.86,
                    ['s'] = 0.99771
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -1.02 + deg_90,
                    ['s'] = 0.5199562
                },

                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 0.108948
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.075341
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = math.pi / 2,
                    ['s'] = 0.5462
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.184435,
                    ['s'] = 2.702649
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.585767,
                    ['s'] = 0.071736
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.217219,
                    ['s'] = 0.886505
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.244089,
                    ['s'] = 0.630598
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.287684,
                    ['s'] = 1.709853
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 5,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.562900,
                    ['s'] = 1.135397
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.875361,
                    ['s'] = 4.197938
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {['time'] = 6, ['commands'] = {}}, {
            ['time'] = 7,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 1.082989,
                    ['s'] = 1.356068
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 12,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -0.061324,
                    ['s'] = 0.955516
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.660788,
                    ['s'] = 0.225064
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = 0.212901,
                    ['s'] = 1.290359
                }
            }
        }, {
            ['time'] = 13,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.563596,
                    ['s'] = 2.338242
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 14,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.354295,
                    ['s'] = 10.930402
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 15,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 1.366473,
                    ['s'] = 2.191562
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 16,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.759204
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 0.228547,
                    ['s'] = 0.340785
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.173658,
                    ['s'] = 0.874428
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 1.426108,
                    ['s'] = 0.162787
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.826259,
                    ['s'] = 3.341829
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 17,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.327249,
                    ['r'] = 47.266
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.160009,
                    ['s'] = 1.669857
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {
            ['time'] = 22,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = 0.186225,
                    ['s'] = 0.928310
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.612070,
                    ['s'] = 0.182693
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = 0.107833,
                    ['s'] = 0.394005
                }
            }
        }, {
            ['time'] = 26,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.544788,
                    ['s'] = 6.162637
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.567242,
                    ['s'] = 1.942624
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.000000,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.000000
                }
            }
        }, {['time'] = 30, ['commands'] = {}}
    },
    ["UPBODY_AIMING"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                -- {['c']='turn',['p']='center', ['a']=z_axis, ['t']=-0.287310, ['s']=0.615665},
                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 1.315678
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 1.315678
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = y_axis,
                    ['t'] = 0.5234,
                    ['s'] = 1.007879
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.37769
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.059612,
                    ['s'] = 0.127739
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.479208,
                    ['s'] = 1.026874
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.169718,
                    ['s'] = 0.48891
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = 2.3526900,
                    ['s'] = 3.198304
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.3495886,
                    ['s'] = 0.405196
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = 1.2671090,
                    ['s'] = 0.50394
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = deg_90 * 2 + deg_45,
                    ['s'] = 2.668237
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -1 * deg_45,
                    ['s'] = 1.80692
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = -1 * deg_45,
                    ['s'] = 1.77392
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -3 * deg_45 + deg_45 / 2,
                    ['s'] = 0.929477
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.21964
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = 2.5 * deg_45,
                    ['s'] = 4.221870
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1 * deg_90 + deg_45,
                    ['s'] = 7.328537
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.456564
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -1 * deg_45 - 0.2,
                    ['s'] = 7.078054
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 6.162637
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0,
                    ['s'] = 1.942624
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0,
                    ['s'] = 0.000000
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 6.162637
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0,
                    ['s'] = 1.942624
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0,
                    ['s'] = 0.000000
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.000000
                }
            }
        }, {['time'] = 4, ['commands'] = {}}

    },
    ["DEATH"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.012275,
                    ['s'] = 0.040917
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.038357,
                    ['s'] = 0.127856
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.391733,
                    ['s'] = 2.030506
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.773810,
                    ['s'] = 2.738270
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.118065,
                    ['s'] = 3.828865
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.616990,
                    ['s'] = 2.420037
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.180666,
                    ['s'] = 1.354995
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.450301,
                    ['s'] = 8.218482
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.526147,
                    ['s'] = 0.685053
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.227333,
                    ['s'] = 4.788938
                }
            }
        }, {
            ['time'] = 4,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.489307,
                    ['s'] = 4.893069
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.147165,
                    ['s'] = 1.471653
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.039268,
                    ['s'] = 0.392682
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.295494,
                    ['s'] = 2.954939
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.074379,
                    ['s'] = 0.743790
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.042007,
                    ['s'] = 0.420068
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.451120,
                    ['s'] = 4.511197
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.245891,
                    ['s'] = 1.001871
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.091405,
                    ['s'] = 0.914051
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.349365,
                    ['s'] = 3.493646
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.009591,
                    ['s'] = 0.095907
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.019255,
                    ['s'] = 0.192550
                }
            }
        }, {
            ['time'] = 5,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = x_axis,
                    ['t'] = 0.046549,
                    ['s'] = 0.698232
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = -0.007968,
                    ['s'] = 0.119518
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = 0.264523,
                    ['s'] = 3.967850
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.556859,
                    ['s'] = 1.627131
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.046874,
                    ['s'] = 1.237042
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -0.002497,
                    ['s'] = 4.646155
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = 1.071996,
                    ['s'] = 21.050318
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.727727,
                    ['s'] = 4.910329
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.034440,
                    ['s'] = 12.492974
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = -0.273762,
                    ['s'] = 4.106432
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.150280,
                    ['s'] = 2.254205
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.234367,
                    ['s'] = 0.805511
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.009742,
                    ['s'] = 3.304197
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.163538,
                    ['s'] = 5.172638
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.037093,
                    ['s'] = 1.426796
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -2.718354,
                    ['s'] = 6.062516
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.695841,
                    ['s'] = 2.545855
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.124604,
                    ['s'] = 6.034559
                }
            }
        }, {
            ['time'] = 7,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = x_axis,
                    ['t'] = 0.840329,
                    ['s'] = 1.984450
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = -0.143841,
                    ['s'] = 0.339683
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = 0.095761,
                    ['s'] = 0.421907
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.522945,
                    ['s'] = 0.201831
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.148411,
                    ['s'] = 0.7475
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.044366,
                    ['s'] = 0.030590
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.207624,
                    ['s'] = 0.219674
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.159147,
                    ['s'] = 0.583815
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.392899,
                    ['s'] = 0.877229
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.000000,
                    ['s'] = 1.173266
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.000000,
                    ['s'] = 0.644059
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.180666,
                    ['s'] = 0.230146
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.372730,
                    ['s'] = 0.470339
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.235834,
                    ['s'] = 0.060343
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.071377,
                    ['s'] = 0.120166
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.641107,
                    ['s'] = 1.750452
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.057897,
                    ['s'] = 0.404926
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.006977,
                    ['s'] = 0.073671
                }
            }
        }, {
            ['time'] = 9,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -1.295679,
                    ['s'] = 0.764297
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.151824,
                    ['s'] = 0.108569
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.754365,
                    ['s'] = 0.782961
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -3.430196,
                    ['s'] = 22.510961
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 1.296987,
                    ['s'] = 2.846302
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -4.250356,
                    ['s'] = 21.079579
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.387768,
                    ['s'] = 1.030982
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.277694,
                    ['s'] = 1.203358
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 0.749283,
                    ['s'] = 1.942336
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1.144068,
                    ['s'] = 7.871433
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.406044,
                    ['s'] = 1.448982
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.368319,
                    ['s'] = 1.218576
                }
            }
        }, {
            ['time'] = 10,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.058430,
                    ['s'] = 0.138466
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.124140,
                    ['s'] = 0.487492
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.272142,
                    ['s'] = 0.358772
                }
            }
        }, {
            ['time'] = 12,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 0.092614,
                    ['s'] = 1.844275
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.018919,
                    ['s'] = 0.554967
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.021374,
                    ['s'] = 0.098539
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -0.783288,
                    ['s'] = 1.759537
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.308334,
                    ['s'] = 0.310713
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.062053,
                    ['s'] = 0.039960
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -1.211158,
                    ['s'] = 2.443076
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.148861,
                    ['s'] = 0.389846
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.039379,
                    ['s'] = 0.198665
                }
            }
        }, {
            ['time'] = 14,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.007921,
                    ['s'] = 0.008487
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.001015,
                    ['s'] = 0.001087
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.453327,
                    ['s'] = 0.292137
                }
            }
        }, {
            ['time'] = 15,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -2.595122,
                    ['s'] = 1.043842
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 1.372088,
                    ['s'] = 0.093876
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -3.400448,
                    ['s'] = 1.062385
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1.150837,
                    ['s'] = 0.005488
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.399083,
                    ['s'] = 0.005645
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.702959,
                    ['s'] = 0.271329
                }
            }
        }, {
            ['time'] = 19,
            ['commands'] = {

                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 2.378822,
                    ['s'] = 4.899016
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.417579,
                    ['s'] = 0.854271
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.395614,
                    ['s'] = 0.893546
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 2.060633,
                    ['s'] = 3.970733
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.009120,
                    ['s'] = 0.360571
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.337228,
                    ['s'] = 0.119293
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.579282,
                    ['s'] = 1.705702
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.302480,
                    ['s'] = 0.12544
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.294464,
                    ['s'] = 0.498023
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.200526,
                    ['s'] = 1.318215
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.086898,
                    ['s'] = 0.080821
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = 1.142460,
                    ['s'] = 1.541529
                }
            }
        }, {
            ['time'] = 20,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.651947,
                    ['s'] = 0.613983
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.074181,
                    ['s'] = 0.205160
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.111658,
                    ['s'] = 0.166019
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.451369,
                    ['s'] = 0.106002
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.363077,
                    ['s'] = 1.067951
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 1.133079,
                    ['s'] = 0.639659
                }
            }
        }, {
            ['time'] = 31,
            ['commands'] = {
                {
                    ['c'] = 'move',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = -390.881045,
                    ['s'] = 420.848571
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = x_axis,
                    ['t'] = 1.601398,
                    ['s'] = 2.075642
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = -0.595451,
                    ['s'] = 1.231664
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = -0.032034,
                    ['s'] = 0.348530
                }
            }
        }, {
            ['time'] = 33,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 2.377244,
                    ['s'] = 0.005260
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.236271,
                    ['s'] = 0.604358
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.304821,
                    ['s'] = 0.302644
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 1.046275,
                    ['s'] = 3.381194
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.120014,
                    ['s'] = 0.430447
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.102346,
                    ['s'] = 1.465248
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.555597,
                    ['s'] = 0.078950
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.304979,
                    ['s'] = 0.8328
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.891049,
                    ['s'] = 3.951710
                }
            }
        }, {
            ['time'] = 38,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -1.452320,
                    ['s'] = 0.261068
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.042352,
                    ['s'] = 0.323627
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -0.059170,
                    ['s'] = 1.355892
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = -0.375636,
                    ['s'] = 0.119579
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = -0.288793,
                    ['s'] = 1.029268
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = 1.300624,
                    ['s'] = 0.264544
                }
            }
        }, {
            ['time'] = 39,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -5.167154,
                    ['s'] = 5.511498
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 1.309442,
                    ['s'] = 0.134242
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -5.908609,
                    ['s'] = 5.374632
                }
            }
        }, {
            ['time'] = 42,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = x_axis,
                    ['t'] = 1.620991,
                    ['s'] = 0.73474
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = y_axis,
                    ['t'] = -0.955859,
                    ['s'] = 1.351527
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'center',
                    ['a'] = z_axis,
                    ['t'] = -0.045979,
                    ['s'] = 0.52293
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 2.346144,
                    ['s'] = 0.155497
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.118839,
                    ['s'] = 0.587160
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = -0.340214,
                    ['s'] = 0.176966
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = x_axis,
                    ['t'] = 0.890206,
                    ['s'] = 0.260114
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = y_axis,
                    ['t'] = -0.562421,
                    ['s'] = 1.137392
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg2',
                    ['a'] = z_axis,
                    ['t'] = 0.560960,
                    ['s'] = 0.764357
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = x_axis,
                    ['t'] = 0.655753,
                    ['s'] = 1.079720
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = y_axis,
                    ['t'] = 0.104544,
                    ['s'] = 0.172549
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Torso',
                    ['a'] = z_axis,
                    ['t'] = 0.469124,
                    ['s'] = 0.26328
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.552817,
                    ['s'] = 0.13902
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.310193,
                    ['s'] = 0.26073
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.603548,
                    ['s'] = 1.437505
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = x_axis,
                    ['t'] = -0.717913,
                    ['s'] = 0.862312
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = y_axis,
                    ['t'] = 0.087034,
                    ['s'] = 0.0226
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg2',
                    ['a'] = z_axis,
                    ['t'] = -0.133681,
                    ['s'] = 2.126901
                }
            }
        }, {['time'] = 45, ['commands'] = {}}, {
            ['time'] = 48,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = x_axis,
                    ['t'] = 1.990833,
                    ['s'] = 1.184371
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = y_axis,
                    ['t'] = 0.207123,
                    ['s'] = 1.086542
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.704333,
                    ['s'] = 3.481824
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = x_axis,
                    ['t'] = -1.443258,
                    ['s'] = 0.365196
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = y_axis,
                    ['t'] = -0.449373,
                    ['s'] = 2.531888
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpLeg1',
                    ['a'] = z_axis,
                    ['t'] = 0.314086,
                    ['s'] = 0.964873
                }
            }
        }, {
            ['time'] = 49,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.513740,
                    ['s'] = 1.382072
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.467071,
                    ['s'] = 5.412517
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.145750,
                    ['s'] = 0.340919
                }
            }
        }, {['time'] = 50, ['commands'] = {}}, {
            ['time'] = 52,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.635789,
                    ['s'] = 0.732294
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.138901,
                    ['s'] = 1.969022
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = -0.112834,
                    ['s'] = 0.197493
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1.151454,
                    ['s'] = 0.2315
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.399043,
                    ['s'] = 0.0148
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.704849,
                    ['s'] = 0.7091
                }
            }
        }, {
            ['time'] = 53,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = -4.825895,
                    ['s'] = 1.462541
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = 1.367499,
                    ['s'] = 0.248816
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = -5.618681,
                    ['s'] = 1.242548
                }
            }
        }, {
            ['time'] = 56,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -1.463935,
                    ['s'] = 0.87112
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.122121,
                    ['s'] = 0.598272
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -0.317984,
                    ['s'] = 1.941101
                }
            }
        }, {
            ['time'] = 57,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.085227,
                    ['s'] = 5.505620
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.734328,
                    ['s'] = 8.732288
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.381708,
                    ['s'] = 4.945422
                }
            }
        }, {['time'] = 60, ['commands'] = {}}
    },
    ["UPBODY_STANDING_GUN"] = {
        {
            ['time'] = 1,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = x_axis,
                    ['t'] = 1.761476 + deg_90,
                    ['s'] = 6.67402
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = y_axis,
                    ['t'] = -0.460466 - deg_45,
                    ['s'] = 9.9771
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm2',
                    ['a'] = z_axis,
                    ['t'] = 1.401301,
                    ['s'] = 2.99562
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1.567193,
                    ['s'] = 1.208948
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.002495,
                    ['s'] = 1.75341
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.605631,
                    ['s'] = 1.2462
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = x_axis,
                    ['t'] = -2.56,
                    ['s'] = 0.67402
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = y_axis,
                    ['t'] = 0.86,
                    ['s'] = 0.99771
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'LowArm1',
                    ['a'] = z_axis,
                    ['t'] = -1.02 + deg_90,
                    ['s'] = 0.5199562
                },

                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 0.108948
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.075341
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm1',
                    ['a'] = z_axis,
                    ['t'] = math.pi / 2,
                    ['s'] = 0.5462
                },

                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = x_axis,
                    ['t'] = 0,
                    ['s'] = 0.67402
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = y_axis,
                    ['t'] = 0,
                    ['s'] = 0.99771
                },
                {
                    ['c'] = 'turn',
                    ['p'] = 'Gun',
                    ['a'] = z_axis,
                    ['t'] = 0,
                    ['s'] = 0.5199562
                }

            }
        }, {
            ['time'] = 3,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.377194,
                    ['s'] = 0.381404
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.150969,
                    ['s'] = 0.040773
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.113492,
                    ['s'] = 0.159586
                }
            }
        }, {
            ['time'] = 13,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.359545,
                    ['s'] = 0.176491
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = -0.004512,
                    ['s'] = 1.554812
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.112196,
                    ['s'] = 0.012952
                }
            }
        }, {['time'] = 15, ['commands'] = {}}, {
            ['time'] = 16,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.582607,
                    ['s'] = 0.955981
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.044248,
                    ['s'] = 0.208969
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.124763,
                    ['s'] = 0.053857
                }
            }
        }, {
            ['time'] = 17,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = x_axis,
                    ['t'] = -1.509087,
                    ['s'] = 0.145264
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = y_axis,
                    ['t'] = 0.042677,
                    ['s'] = 0.100454
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'UpArm2',
                    ['a'] = z_axis,
                    ['t'] = -0.604319,
                    ['s'] = 0.003282
                }
            }
        }, {
            ['time'] = 23,
            ['commands'] = {
                {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = x_axis,
                    ['t'] = 0.250059,
                    ['s'] = 1.425205
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = y_axis,
                    ['t'] = 0.137379,
                    ['s'] = 0.399133
                }, {
                    ['c'] = 'turn',
                    ['p'] = 'Head',
                    ['a'] = z_axis,
                    ['t'] = 0.060296,
                    ['s'] = 0.276286
                }
            }
        }, {['time'] = 29, ['commands'] = {}},
        {['time'] = 30, ['commands'] = {}}, {['time'] = 90, ['commands'] = {}}
    }
};
