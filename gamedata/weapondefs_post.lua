local managed=VFS.Include('gamedata/weapon_fire_audio_defs.lua').weapons
for name,def in pairs(WeaponDefs) do
    if managed[name] then
        -- Unit FireWeapon/EndBurst pushes own playback. Do not layer an engine
        -- salvo recording over the shared local sound group.
        def.soundstart=nil
        def.soundStart=nil
        def.customparams=def.customparams or {}
        def.customparams.fire_audio_family=managed[name]
    end
end
