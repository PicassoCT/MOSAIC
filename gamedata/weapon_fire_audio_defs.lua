-- Extend these profiles to opt other weapon families into push-driven audio.
return {
    weapons={
        machinegun='machinegun', heavymachinegun='machinegun', submachingegun='machinegun',
        aamachinegun='machinegun', cgunshipmg='machinegun',
        covermachinegun='machinegun', escortmachinegun='machinegun', escortantiair='machinegun',
    },
    families={
        machinegun={clips='gamedata/machinegun_audio_clips.lua',radius=384,volume=.6,maxDistance=2400},
    },
}
