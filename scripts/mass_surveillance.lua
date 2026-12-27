-- Fixed cameras cover all four approaches. No tracking or reveal thread.
function script.Create()
    Spring.SetUnitBlocking(unitID,false)
end

function script.Killed()
    return 0
end
