-- The bucket is about ten model units wide; keep contact/dump dust inside it.
return {
    excavator_dust = {
        dust = {
            air=true, ground=true, water=false,
            class="CSimpleParticleSystem", count=1,
            properties={
                airdrag=0.9, directional=false,
                colormap="0.32 0.28 0.22 0.22  0.25 0.22 0.18 0.12  0.20 0.18 0.15 0",
                emitrot=60, emitrotspread=25, emitvector="0, 1, 0",
                gravity="0, -0.015, 0", numparticles=4,
                particlelife=14, particlelifespread=8,
                particlesize=1.5, particlesizespread=1,
                particlespeed=0.45, particlespeedspread=0.3,
                pos="0, 0, 0", sizegrowth=0.08, sizemod=1,
                texture="smokeSwirls", useairlos=false,
            },
        },
    },
}
