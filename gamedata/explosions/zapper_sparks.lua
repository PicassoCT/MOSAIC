-- Short blue arcs and a spray of white-hot sparks at the chassis midpoint.
return {
    zapper_sparks = {
        arcs = {
            air=true, ground=true, water=true,
            class=[[CSimpleParticleSystem]], count=1,
            properties={
                texture=[[lightening]], colormap=[[0.85 1 1 0.12  0.1 0.5 1 0.07  0 0 0 0]],
                pos=[[-4 r8, -2 r4, -4 r8]], gravity=[[0, 0, 0]],
                emitvector=[[0, 1, 0]], emitrot=90, emitrotspread=90,
                numparticles=4, particlelife=4, particlelifespread=4,
                particlesize=6, particlesizespread=5, sizegrowth=-0.3, sizemod=1,
                particlespeed=0.6, particlespeedspread=1, airdrag=0.85,
                directional=false, useairlos=false,
            },
        },
        sparks = {
            air=true, ground=true, water=true,
            class=[[CSimpleParticleSystem]], count=1,
            properties={
                texture=[[flare]], colormap=[[1 1 1 0.2  0.45 0.85 1 0.12  0.1 0.35 1 0.05  0 0 0 0]],
                pos=[[0, 0, 0]], gravity=[[0, -0.32, 0]],
                emitvector=[[0, 1, 0]], emitrot=55, emitrotspread=40,
                numparticles=9, particlelife=7, particlelifespread=6,
                particlesize=1.3, particlesizespread=1, sizegrowth=-0.08, sizemod=1,
                particlespeed=2, particlespeedspread=2.5, airdrag=0.94,
                directional=true, useairlos=false,
            },
        },
    },
}
