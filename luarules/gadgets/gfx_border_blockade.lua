function gadget:GetInfo()
    return {name='Border blockade warning',desc='Land-only orange/black holograms with evacuation openings',
        author='MOSAIC contributors',license='GPL3',layer=1,enabled=true}
end
if gadgetHandler:IsSyncedCode() then return end
local geometry=VFS.Include('luarules/gadgets/include/border_warning_geometry.lua')
local shader,list,timeUniform
local labels,lastBuild={},-150
local checkpoint=UnitDefNames.checkpoint.id
local function release()
    if list then gl.DeleteList(list);list=nil end
    labels={}
end
function gadget:Initialize()
    shader=gl.CreateShader({
        vertex=[[#version 150 compatibility
            out vec2 panelUV;
            void main(){panelUV=gl_MultiTexCoord0.xy;gl_Position=gl_ModelViewProjectionMatrix*gl_Vertex;}
        ]],
        fragment=[[#version 150 compatibility
            in vec2 panelUV; uniform float effectTime; out vec4 fragColor;
            void main(){
                float stripe=step(0.5,fract((panelUV.x+panelUV.y*0.85)/48.0));
                vec3 color=mix(vec3(0.015,0.02,0.015),vec3(1.0,0.36,0.025),stripe);
                float edge=smoothstep(0.0,5.0,panelUV.y)*(1.0-smoothstep(56.0,64.0,panelUV.y));
                float scan=0.78+0.22*step(0.35,fract(panelUV.y/3.0-effectTime*0.35));
                fragColor=vec4(color,mix(0.24,0.48,stripe)*edge*scan);
            }
        ]],
    })
    if not shader then Spring.Echo('Border warning shader unavailable: '..(gl.GetShaderLog() or ''));gadgetHandler:RemoveGadget(self);return end
    timeUniform=gl.GetUniformLocation(shader,'effectTime')
end
local function rebuild(frame)
    release()
    local gaps={}
    local _,fullView=Spring.GetSpectatingState()
    local ally=Spring.GetMyAllyTeamID()
    for _,id in ipairs(Spring.GetAllUnits()) do
        if Spring.GetUnitDefID(id)==checkpoint and Spring.GetUnitRulesParam(id,'evacuation_exit_active')==1 then
            local los=Spring.GetUnitLosState(id,ally)
            if fullView or Spring.GetUnitAllyTeam(id)==ally or (los and los.los) then
                local x,_,z=Spring.GetUnitPosition(id)
                if x then gaps[#gaps+1]=geometry.Gap(Game,x,z,160) end
            end
        end
    end
    local segments
    segments,labels=geometry.Build(Game,Spring.GetGroundHeight,gaps)
    list=gl.CreateList(function()
        gl.BeginEnd(GL.QUADS,function()
            for _,s in ipairs(segments) do
                gl.TexCoord(s[7],0);gl.Vertex(s[1],s[2],s[3])
                gl.TexCoord(s[8],0);gl.Vertex(s[4],s[5],s[6])
                gl.TexCoord(s[8],s[9]);gl.Vertex(s[4],s[5]+s[9],s[6])
                gl.TexCoord(s[7],s[9]);gl.Vertex(s[1],s[2]+s[9],s[3])
            end
        end)
    end)
    lastBuild=frame
end
function gadget:DrawWorld()
    if not shader then return end
    if Spring.GetGameRulesParam('border_blockade_active')~=1 then release();lastBuild=-150;return end
    local frame=Spring.GetGameFrame()
    if not list or frame-lastBuild>=30 then rebuild(frame) end
    gl.PushAttrib(GL.ALL_ATTRIB_BITS)
    gl.DepthTest(GL.LEQUAL);gl.DepthMask(false);gl.Culling(false)
    gl.Blending(GL.SRC_ALPHA,GL.ONE_MINUS_SRC_ALPHA)
    gl.UseShader(shader);gl.Uniform(timeUniform,(frame+(Spring.GetFrameTimeOffset() or 0))/30)
    if list then gl.CallList(list) end
    gl.UseShader(0)
    gl.Color(1,.5,.12,.65)
    for _,p in ipairs(labels) do
        gl.PushMatrix();gl.Translate(p[1],p[2],p[3]);gl.Billboard()
        gl.Text('DANGER / BORDER CLOSED',0,0,10,'oc');gl.PopMatrix()
    end
    gl.PopAttrib()
end
function gadget:Shutdown()
    release()
    if shader then gl.DeleteShader(shader);shader=nil end
end
