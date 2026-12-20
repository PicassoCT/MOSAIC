
deg_90 = 3.141592653589793 / 2.0
deg_45 = 3.141592653589793 / 4.0
deg_1 =  3.141592653589793 / 180.0
x_axis = 1
y_axis = 2
z_axis = 3
-- Arm angles here follow the DAE's X/Y/Z axes. The shield is rigidly
-- mounted to LowArm1, with the grip inside Hand1 and the plate forward.
local rad = math.rad
local function pose(piece, axis, degrees, speed)
    return {c='turn', p=piece, a=axis, t=rad(degrees), s=rad(speed or 0)}
end

return {
    ['FULLBODY_GUARD'] = {{
        time = 0,
        commands = {
            pose('UpArm1', x_axis, 14), pose('UpArm1', y_axis, 6), pose('UpArm1', z_axis, -67),
            pose('LowArm1', x_axis, -11.66), pose('LowArm1', y_axis, -58.15), pose('LowArm1', z_axis, -58.4),
            pose('Shield', x_axis, -53.75), pose('Shield', y_axis, 148.38), pose('Shield', z_axis, -130.87),
            pose('UpArm2', x_axis, 0), pose('UpArm2', y_axis, -55), pose('UpArm2', z_axis, 22),
            pose('LowArm2', x_axis, -30), pose('LowArm2', y_axis, -28), pose('LowArm2', z_axis, 37),
        },
    }},
    ['FULLBODY_DEATH']= {
    {
        ['time'] = 0,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=1.561643, ['s']=3.945068},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=-0.000000, ['s']=0.000000},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.000000, ['s']=0.000000},           
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=1.561643, ['s']=3.945068},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.000000, ['s']=0.000000},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=0.000000, ['s']=0.000000},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.817671, ['s']=0.908523},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.817671, ['s']=0.908523},
        }
    },
    {
        ['time'] = 1,
        ['commands'] = {
            {['c']='turn',['p']='UpArm2', ['a']=x_axis, ['t']=0.169513, ['s']=1.191092},
            {['c']='turn',['p']='UpArm2', ['a']=y_axis, ['t']=-0.782928, ['s']=2.765060},
            {['c']='turn',['p']='UpArm2', ['a']=z_axis, ['t']=-0.663733, ['s']=4.925308},
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=-0.384727, ['s']=2.308364},
        }
    },
    {
        ['time'] = 2,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=x_axis, ['t']=-0.138183, ['s']=4.750976},
            {['c']='turn',['p']='Head', ['a']=y_axis, ['t']=-0.001102, ['s']=0.045908},
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=0.001563, ['s']=0.045224},
        }
    },
    {
        ['time'] = 5,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=x_axis, ['t']=0.387804, ['s']=3.155921},
            {['c']='turn',['p']='Head', ['a']=y_axis, ['t']=0.003698, ['s']=0.028803},
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=-0.003352, ['s']=0.029487},
            -- Keep the baton outside the plate as the shoulder rolls back.
            pose('UpArm2', x_axis, 0, 60),
            {['c']='turn',['p']='UpArm2', ['a']=y_axis, ['t']=-0.983943, ['s']=0.753804},
            {['c']='turn',['p']='UpArm2', ['a']=z_axis, ['t']=0.548507, ['s']=4.545901},
        }
    },
    {
        ['time'] = 6,
        ['commands'] = {
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.087266, ['s']=0.943988},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.009879, ['s']=0.002431},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=-0.009409, ['s']=0.003899},
        }
    },
    {
        ['time'] = 10,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=x_axis, ['t']=0.000000, ['s']=0.646341},
            {['c']='turn',['p']='Head', ['a']=y_axis, ['t']=0.000000, ['s']=0.006164},
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=0.000000, ['s']=0.005586},
        }
    },
    {
        ['time'] = 12,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=2.119484, ['s']=2.789207},
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=2.119484, ['s']=2.789207},
        }
    },
    {
        ['time'] = 13,
        ['commands'] = {
        }
    },
    {
        ['time'] = 17,
        ['commands'] = {
        }
    },
    {
        ['time'] = 18,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=2.614115, ['s']=1.648770},       
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=2.614115, ['s']=1.648770},
        }
    },
    {
        ['time'] = 21,
        ['commands'] = {
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.022280, ['s']=0.092837},
        }
    },
    {
        ['time'] = 27,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=1.190071, ['s']=1.017174},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=0.046580, ['s']=0.033272},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.031719, ['s']=0.022657},
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=2.403156, ['s']=0.253151},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.039986, ['s']=0.047983},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=-0.263444, ['s']=0.316133},
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=1.397352, ['s']=1.676822},
            {['c']='turn',['p']='Torso', ['a']=y_axis, ['t']=1.603779, ['s']=1.924535},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.000002, ['s']=0.000002},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.532400, ['s']=0.203765},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=0.052396, ['s']=0.037425},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=0.007957, ['s']=0.005683},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-1.222989, ['s']=0.289513},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.703427, ['s']=0.502448},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=-0.003957, ['s']=0.002827},
        }
    },
    {
        ['time'] = 28,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=x_axis, ['t']=-0.055650, ['s']=0.079500},
            {['c']='turn',['p']='Head', ['a']=y_axis, ['t']=0.571305, ['s']=0.816150},
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=-0.236308, ['s']=0.337583},
        }
    },
    {
        ['time'] = 42,
        ['commands'] = {
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.636165, ['s']=2.630936},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.024189, ['s']=0.061330},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=-0.027813, ['s']=0.078877},
        }
    },
    {
        ['time'] = 49,
        ['commands'] = {
        }
    },
    {
        ['time'] = 52,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=2.296872, ['s']=0.187560},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=0.043482, ['s']=0.147296},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=0.097409, ['s']=0.636800},           
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=1.530478, ['s']=0.221877},
            {['c']='turn',['p']='Torso', ['a']=y_axis, ['t']=1.633386, ['s']=0.049344},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.000001, ['s']=0.000002},
        }
    },
    {
        ['time'] = 69,
        ['commands'] = {
        }
    },
    {
        ['time'] = 70,
        ['commands'] = {
        }
    },
}
,
    ['FULLBODY_STANDING_IDLE']={
    {
        ['time'] = 1,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=0.209440, ['s']=0.897598},
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.386264, ['s']=0.661743},
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.386264, ['s']=0.661743},
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=0.086083, ['s']=0.172166},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.362567, ['s']=0.747864},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.362567, ['s']=0.747864},
        }
    },
    {
        ['time'] = 2,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=rad(-30) + (0.057004), ['s']=0.213765},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=rad(-28) + (0.002734), ['s']=0.010251},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=rad(37) + (0.034924), ['s']=0.130964},
        }
    },
    {
        ['time'] = 10,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=rad(-30) + (-0.084346), ['s']=0.471167},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=rad(-28) + (-0.001300), ['s']=0.013444},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=rad(37) + (-0.051606), ['s']=0.288432},
        }
    },
    {
        ['time'] = 15,
        ['commands'] = {
            {['c']='turn',['p']='Head', ['a']=z_axis, ['t']=-0.209440, ['s']=0.966644},          
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.077451, ['s']=0.617627},          
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.077451, ['s']=0.617627},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.013564, ['s']=0.747864},           
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.013564, ['s']=0.747864},
        }
    },
    {
        ['time'] = 16,
        ['commands'] = {
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=0.000000, ['s']=0.184463},
        }
    },
    {
        ['time'] = 19,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=rad(-30) + (0.000000), ['s']=0.253039},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=rad(-28) + (0.000000), ['s']=0.003899},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=rad(37) + (0.000000), ['s']=0.154818},
        }
    },
    {
        ['time'] = 28,
        ['commands'] = {
        }
    },
    {
        ['time'] = 29,
        ['commands'] = {
        }
    },
    {
        ['time'] = 30,
        ['commands'] = {
        }
    },
} ,
 ['FULLBODY_BEATDOWN']={
    {
        ['time'] = 1,
        ['commands'] = {
            pose('UpArm1', x_axis, 15, 14), pose('UpArm1', y_axis, 7, 14), pose('UpArm1', z_axis, -66, 14),
            pose('LowArm1', x_axis, -12, 14), pose('LowArm1', y_axis, -58, 14), pose('LowArm1', z_axis, -58, 14),
            pose('UpArm2', x_axis, -18, 90), pose('UpArm2', y_axis, -49, 90), pose('UpArm2', z_axis, 32, 90),
            pose('LowArm2', x_axis, -29, 90), pose('LowArm2', y_axis, -32, 90), pose('LowArm2', z_axis, 58, 90),
            pose('Hand2', z_axis, 12, 90),
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.035307, ['s']=0.396932},
            {['c']='turn',['p']='Torso', ['a']=y_axis, ['t']=-0.000000, ['s']=0.000000},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=-0.240853, ['s']=0.425035},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=0.126251, ['s']=0.001318},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=0.011998, ['s']=0.012412},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=0.211659, ['s']=0.218958},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.135565, ['s']=0.360765},
        }
    },
    {
        ['time'] = 18,
        ['commands'] = {
            pose('UpArm1', x_axis, 13, 14), pose('UpArm1', y_axis, 5, 14), pose('UpArm1', z_axis, -69, 14),
            pose('UpArm2', x_axis, -8, 170), pose('UpArm2', y_axis, -49, 170), pose('UpArm2', z_axis, 37, 170),
            pose('LowArm2', x_axis, -29, 170), pose('LowArm2', y_axis, -33, 170), pose('LowArm2', z_axis, 34, 170),
            pose('Hand2', z_axis, -38, 170),
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.121509, ['s']=0.099464},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=0.015497, ['s']=0.017881},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=-0.021131, ['s']=0.024382},
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=0.057052, ['s']=0.000000},
            {['c']='turn',['p']='Torso', ['a']=y_axis, ['t']=0.000000, ['s']=0.000000},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.288296, ['s']=0.721567},
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.004831, ['s']=0.010936},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.022987, ['s']=0.039442},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=-0.414305, ['s']=0.719280},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.179084, ['s']=0.108799},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.010654, ['s']=0.026635},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=0.000841, ['s']=0.002104},
        }
    },
    {
        ['time'] = 24,
        ['commands'] = {
            pose('LowArm1', x_axis, -11, 14), pose('LowArm1', y_axis, -59, 14), pose('LowArm1', z_axis, -59, 14),
        }
    },
    {
        ['time'] = 30,
        ['commands'] = {
            pose('UpArm1', x_axis, 14, 14), pose('UpArm1', y_axis, 6, 14), pose('UpArm1', z_axis, -67, 14),
            pose('UpArm2', x_axis, 6, 97), pose('UpArm2', y_axis, -54, 97), pose('UpArm2', z_axis, 28, 97),
            pose('LowArm2', x_axis, -30, 97), pose('LowArm2', y_axis, -32, 97), pose('LowArm2', z_axis, 20, 97),
            pose('Hand2', z_axis, -61, 97),
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.204742, ['s']=0.599732},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.067215, ['s']=0.132683},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=0.237645, ['s']=1.955849},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=0.000000, ['s']=0.378754},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=-0.000000, ['s']=0.012855},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=0.000000, ['s']=0.634978},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.136783, ['s']=0.126904},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.069964, ['s']=0.177929},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=-0.659062, ['s']=1.979710},
        }
    },
    {
        ['time'] = 40,
        ['commands'] = {
            pose('UpArm2', x_axis, 0, 90), pose('UpArm2', y_axis, -55, 90), pose('UpArm2', z_axis, 22, 90),
            pose('LowArm1', x_axis, -11.66, 14), pose('LowArm1', y_axis, -58.15, 14), pose('LowArm1', z_axis, -58.4, 14),
            pose('LowArm2', x_axis, -31, 90), pose('LowArm2', y_axis, -28, 90), pose('LowArm2', z_axis, 22, 90),
            pose('Hand2', z_axis, -35, 90),
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=0.000000, ['s']=0.095087},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.000000, ['s']=0.480494},
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.000000, ['s']=0.267055},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=0.000000, ['s']=0.087672},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=0.000000, ['s']=0.309971},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=0.124977, ['s']=0.208295},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.272638, ['s']=1.018912},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.085105, ['s']=0.113561},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=-0.621582, ['s']=0.281097},
        }
    },
    {
        ['time'] = 44,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.260235, ['s']=0.297269},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.000000, ['s']=0.033207},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=0.000000, ['s']=0.045281},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.339998, ['s']=0.144344},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.000000, ['s']=0.182368},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=0.000000, ['s']=1.331962},
        }
    },
    {
        ['time'] = 45,
        ['commands'] = {
            pose('LowArm2', x_axis, -30, 100), pose('LowArm2', y_axis, -28, 100), pose('LowArm2', z_axis, 37, 100),
            pose('Hand2', z_axis, 0, 100),
        }
    },
    {
        ['time'] = 58,
        ['commands'] = {
        }
    },
    {
        ['time'] = 59,
        ['commands'] = {
        }
    },
    {
        ['time'] = 63,
        ['commands'] = {
        }
    },
},
['FULLBODY_WALKING']= {
    {
        ['time'] = 0,
        ['commands'] = {          
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.194831, ['s']=0.825616},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=0.044129, ['s']=0.240190},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.038261, ['s']=0.075179},           
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.572153, ['s']=0.137743},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=-0.020234, ['s']=0.545380},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=-0.464947, ['s']=0.663690},
        }
    },
    {
        ['time'] = 1,
        ['commands'] = {
            {['c']='turn',['p']='LowArm1', ['a']=x_axis, ['t']=-0.416533, ['s']=0.251032},
            {['c']='turn',['p']='LowArm1', ['a']=y_axis, ['t']=0.031883, ['s']=0.118107},
            {['c']='turn',['p']='LowArm1', ['a']=z_axis, ['t']=-0.425821, ['s']=0.356456},
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.469822, ['s']=0.825649},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.120501, ['s']=0.241002},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=-0.018666, ['s']=0.037332},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.292741, ['s']=0.627303},
            {['c']='turn',['p']='UpArm1', ['a']=x_axis, ['t']=0.584789, ['s']=1.460520},
            {['c']='turn',['p']='UpArm1', ['a']=y_axis, ['t']=1.107767, ['s']=0.192413},
            {['c']='turn',['p']='UpArm1', ['a']=z_axis, ['t']=0.870605, ['s']=2.076057},
            {['c']='turn',['p']='UpArm2', ['a']=x_axis, ['t']=-0.819673, ['s']=1.639346},
            {['c']='turn',['p']='UpArm2', ['a']=y_axis, ['t']=-0.983888, ['s']=0.350732},
            {['c']='turn',['p']='UpArm2', ['a']=z_axis, ['t']=0.783724, ['s']=1.567447},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=0.338956, ['s']=0.557528},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.084066, ['s']=0.042509},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=-0.285359, ['s']=0.569185},
        }
    },
    {
        ['time'] = 2,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=0.037875, ['s']=0.191119},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=-0.196551, ['s']=0.455325},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=0.462531, ['s']=0.720863},
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.000000, ['s']=0.482950},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.000000, ['s']=0.002044},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=-0.276093, ['s']=0.591396},
        }
    },
    {
        ['time'] = 13,
        ['commands'] = {
            {['c']='turn',['p']='LowArm1', ['a']=x_axis, ['t']=-0.270787, ['s']=0.156156},
            {['c']='turn',['p']='LowArm1', ['a']=y_axis, ['t']=0.040667, ['s']=0.009411},
            {['c']='turn',['p']='LowArm1', ['a']=z_axis, ['t']=-0.208570, ['s']=0.232769},
            {['c']='turn',['p']='UpArm1', ['a']=x_axis, ['t']=-0.556881, ['s']=1.427088},
            {['c']='turn',['p']='UpArm1', ['a']=y_axis, ['t']=1.004703, ['s']=0.128830},
            {['c']='turn',['p']='UpArm1', ['a']=z_axis, ['t']=-0.913611, ['s']=2.230270},
        }
    },
    {
        ['time'] = 15,
        ['commands'] = {
            {['c']='turn',['p']='Torso', ['a']=x_axis, ['t']=0.000000, ['s']=0.000000},
            {['c']='turn',['p']='Torso', ['a']=y_axis, ['t']=-0.000000, ['s']=0.000000},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=-0.293209, ['s']=0.676096},
        }
    },
    {
        ['time'] = 16,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=0.001695, ['s']=0.049338},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=0.097715, ['s']=0.401271},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=0.588277, ['s']=0.171472},
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.410793, ['s']=0.259155},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=0.141212, ['s']=0.116500},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.063097, ['s']=0.029803},
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.884205, ['s']=0.731265},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.117093, ['s']=0.006015},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=-0.110302, ['s']=0.161711},
            {['c']='turn',['p']='UpArm2', ['a']=x_axis, ['t']=0.941543, ['s']=2.401659},
            {['c']='turn',['p']='UpArm2', ['a']=y_axis, ['t']=-0.651413, ['s']=0.453375},
            {['c']='turn',['p']='UpArm2', ['a']=z_axis, ['t']=-0.751433, ['s']=2.093395},
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.000000, ['s']=0.000000},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=0.000000, ['s']=0.000000},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=0.101044, ['s']=0.435158},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=0.528937, ['s']=1.321309},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=0.290361, ['s']=0.372714},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=0.033377, ['s']=0.597988},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.640996, ['s']=1.175943},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.003851, ['s']=0.096259},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=0.496754, ['s']=0.938535},
        }
    },
    {
        ['time'] = 33,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.167058, ['s']=1.654954},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.027368, ['s']=0.207056},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=-0.012189, ['s']=0.226416},
        }
    },
    {
        ['time'] = 37,
        ['commands'] = {
            {['c']='turn',['p']='UpArm1', ['a']=x_axis, ['t']=-0.000000, ['s']=0.759383},
            {['c']='turn',['p']='UpArm1', ['a']=y_axis, ['t']=1.175646, ['s']=0.233105},
            {['c']='turn',['p']='UpArm1', ['a']=z_axis, ['t']=-0.000000, ['s']=1.245833},
        }
    },
    {
        ['time'] = 38,
        ['commands'] = {
            {['c']='turn',['p']='LowArm2', ['a']=x_axis, ['t']=0.127064, ['s']=0.179100},
            {['c']='turn',['p']='LowArm2', ['a']=y_axis, ['t']=0.015934, ['s']=0.116829},
            {['c']='turn',['p']='LowArm2', ['a']=z_axis, ['t']=0.126128, ['s']=0.660213},
            {['c']='turn',['p']='UpArm2', ['a']=x_axis, ['t']=-0.000000, ['s']=1.345062},
            {['c']='turn',['p']='UpArm2', ['a']=y_axis, ['t']=-1.159254, ['s']=0.725487},
            {['c']='turn',['p']='UpArm2', ['a']=z_axis, ['t']=0.000000, ['s']=1.073475},
        }
    },
    {
        ['time'] = 41,
        ['commands'] = {
            {['c']='turn',['p']='LowArm1', ['a']=x_axis, ['t']=-0.316120, ['s']=0.085000},
            {['c']='turn',['p']='LowArm1', ['a']=y_axis, ['t']=-0.015360, ['s']=0.105050},
            {['c']='turn',['p']='LowArm1', ['a']=z_axis, ['t']=-0.283239, ['s']=0.140004},
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.440934, ['s']=0.069556},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=-0.006320, ['s']=0.340457},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.064147, ['s']=0.002422},
            {['c']='turn',['p']='Torso', ['a']=z_axis, ['t']=0.000000, ['s']=0.462961},
            {['c']='turn',['p']='UpLeg1', ['a']=x_axis, ['t']=-0.430471, ['s']=1.599013},
            {['c']='turn',['p']='UpLeg1', ['a']=y_axis, ['t']=0.277499, ['s']=0.021437},
            {['c']='turn',['p']='UpLeg1', ['a']=z_axis, ['t']=-0.092508, ['s']=0.209808},
            {['c']='turn',['p']='UpLeg2', ['a']=x_axis, ['t']=-0.021905, ['s']=1.031819},
            {['c']='turn',['p']='UpLeg2', ['a']=y_axis, ['t']=-0.105206, ['s']=0.168925},
            {['c']='turn',['p']='UpLeg2', ['a']=z_axis, ['t']=0.007864, ['s']=0.814816},
        }
    },
    {
        ['time'] = 42,
        ['commands'] = {
            {['c']='turn',['p']='UpBody', ['a']=x_axis, ['t']=0.225377, ['s']=0.397723},
            {['c']='turn',['p']='UpBody', ['a']=y_axis, ['t']=-0.000954, ['s']=0.001683},
            {['c']='turn',['p']='UpBody', ['a']=z_axis, ['t']=-0.000108, ['s']=0.178503},
        }
    },
    {
        ['time'] = 46,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg2', ['a']=x_axis, ['t']=0.056997, ['s']=0.253987},
            {['c']='turn',['p']='LowLeg2', ['a']=y_axis, ['t']=-0.000000, ['s']=0.063158},
            {['c']='turn',['p']='LowLeg2', ['a']=z_axis, ['t']=0.000000, ['s']=0.028128},
        }
    },
    {
        ['time'] = 54,
        ['commands'] = {
            {['c']='turn',['p']='LowLeg1', ['a']=x_axis, ['t']=0.635160, ['s']=1.165354},
            {['c']='turn',['p']='LowLeg1', ['a']=y_axis, ['t']=-0.083973, ['s']=0.465919},
            {['c']='turn',['p']='LowLeg1', ['a']=z_axis, ['t']=0.078357, ['s']=0.085261},
        }
    },
    {
        ['time'] = 57,
        ['commands'] = {
        }
    },
    {
        ['time'] = 59,
        ['commands'] = {
        }
    },
    {
        ['time'] = 60,
        ['commands'] = {
        }
    },
}

}

