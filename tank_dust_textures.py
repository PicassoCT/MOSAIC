"""Check actual tank CEG dust textures against the engine's premultiplied blend."""
from pathlib import Path
import subprocess
from PIL import Image

probe = r'''
lowerkeys=function(t) local r={} for k,v in pairs(t) do r[k:lower()]=v end return r end
VFS={Include=dofile}
Tank={New=function(self,t) return setmetatable(t or {},{__index=self}) end}
local units=dofile('units/shared/chasis/ground/wheels/Tank.lua')
local weapons=dofile('weapons/military_support.lua')
local file=assert(io.open('scripts/tankscript.lua'))
local script=file:read('*a');file:close()
local fire=assert(script:match('function script.FireWeapon1%(%)\n(.-)function script.StartMoving'))
local names={}
for _,unit in pairs(units) do
    for code in fire:gmatch('EmitSfx%([^,]+,%s*(%d+)%)') do
        names[assert(unit.sfxtypes.explosiongenerators[tonumber(code)-1023]):gsub('^custom:','')]=true
    end
    for _,weapon in pairs(unit.weapons) do
        names[assert(weapons[weapon.name].explosiongenerator):gsub('^custom:','')]=true
    end
end
for name in fire:gmatch('spawnCegAtPieceGround%([^,]+,[^,]+,%s*"([^"]+)"') do names[name]=true end
local dust=dofile('gamedata/explosions/dirt.lua')
for name,base in pairs(dust.dirt) do
    local tank=assert(dust.tank_dust[name])
    for key,value in pairs(base) do
        if key~='properties' then assert(tank[key]==value,'tank dust changed component behaviour') end
    end
    for key,value in pairs(base.properties) do
        if key~='texture' then assert(tank.properties[key]==value,'tank dust changed '..key) end
    end
end
for name in pairs(names) do
    local effects=name=='tank_dust' and dust or dofile('gamedata/explosions/'..name..'.lua')
    for component,settings in pairs(assert(effects[name],name)) do
        if component:match('^dirt') and settings.class=='CSimpleParticleSystem' then
            print(name..'/'..component..'\t'..assert(settings.properties.texture))
        end
    end
end
'''
result = subprocess.run(['lua5.2', '-'], input=probe, text=True, capture_output=True, check=True)
textures = {p.stem.lower(): p for p in Path('bitmaps/ProjectileTextures').iterdir() if p.is_file()}
textures.update({p.stem.lower(): p for p in Path('bitmaps').iterdir() if p.is_file()})
checked = set()
components = 0
for line in result.stdout.splitlines():
    component, name = line.split('\t')
    components += 1
    path = textures[name.lower()]
    rgba = Image.open(path).convert('RGBA')
    # GL_ONE adds source RGB even at zero alpha. Bright invisible texels become
    # bright outlines, amplified as multiple dust billboards overlap.
    # Allow the faint residual color in the authored soft edge, not its old
    # full-white (255) matte. A 32/255 ceiling catches that visible border.
    bad = sum(1 for r, g, b, a in rgba.getdata() if a <= 3 and max(r, g, b) > 32)
    assert bad == 0, f'{component}: {path} has {bad} bright transparent texels'
    checked.add(name)
assert components > 0, 'no tank dust components exercised'
print(f'PASS: {components} dust layers across real tank firing/impact CEGs; clean transparent RGB in {sorted(checked)}; motion/timing preserved')
