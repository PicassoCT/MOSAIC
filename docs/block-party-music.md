# Here to Stay in MOSAIC

The band plays only during peacetime. When the city leaves its normal state, the music fades back to the ambient playlist. The band can start again once peace returns.

Zoom in on a civilian **Band stage** truck. The existing Music Player widget switches from ambient music to the block party when its visible carrier comes within 650 world units of your camera. Camera height counts. Volume reaches your music setting within 200 units. Returning to the strategic view, turning away, losing sight of the vehicle or destroying it fades the party out and starts the appropriate ambient playlist again. Leaving beyond 850 units prevents rapid switches near the entry threshold.

## The music

Here to Stay is a branching instrumental. Two versions of the refrain alternate. Between them the player follows two to four of the nine verses. Each verse has three direct exits, one into each mood. The player avoids recent repeats and keeps all routing local to the listener. Zooming out long enough to finish the fade resets the route.

| Mood | Sections |
| --- | --- |
| Refrain | Here to Stay, Who's Singing? |
| Joy | Sweet Water, Little Wins, One More Song |
| Grief | Nana's Tune, The Bigger Half, Red on the Bay |
| Rage | Rent Is Due, Kill the Meter, Look Up |

The [section table and lyrics](../luaui/widgets_mosaic/include/blockparty_graph.lua) pair each [audio file](../sounds/blockparty) with eight bars of lyrics. Each pair of lines covers two bars. The words in parentheses belong to the crowd. The same mango question appears as a joyful shout in Sweet Water and a whisper in The Bigger Half.

All audio was generated with Sound, edited into sections and leveled for transitions. Each stereo Ogg Vorbis file has 672,000 sample frames at 44,100 Hz. That gives exactly 32 beats at 126 BPM. Keep this length, beat alignment and sample rate for replacements.

## Vehicle detection

The [service payload catalog](https://github.com/PicassoCT/MOSAIC/blob/a1ed9649579ad70329381d13b56051c5824e274d/scripts/lib_truck_service_payloads.lua) already includes a Band stage. [The payload script](https://github.com/PicassoCT/MOSAIC/blob/a1ed9649579ad70329381d13b56051c5824e274d/scripts/truckServicePayloadScript.lua) sets its tooltip to the selected variant description. The audio helper matches that exact catalog description on an attached `truckpayloadservice` and independently checks the carrier's line of sight and camera visibility. It does not create or reroute traffic. The existing stage model supplies the visuals.

For a new event or a dedicated truck, mark the carrier from its synced gadget or unit script. No change to the stock band vehicle is required. Set the value to zero at the end of the event. An explicit zero also mutes the built-in Band stage for that carrier.

```lua
Spring.SetUnitRulesParam(truckID, "block_party_active", 1, {inlos = true})
-- When the event ends
Spring.SetUnitRulesParam(truckID, "block_party_active", 0, {inlos = true})
```

## Local LuaUI controls

The song branches automatically. A widget can request a particular family at the next eight-bar boundary. The last valid request wins. The two lyric strings are provided for an optional caption display. The widget leaves the in-game screen clear.

```lua
local m = WG.Music
if m and m.GetBlockPartySection then
    local id, title, family = m.GetBlockPartySection()
    if id then
        local line, response = m.GetBlockPartyLyrics()
        -- On a user action, choose one of "joy", "sad", "rage" or "hub".
        -- m.RequestBlockPartyMood("rage")
    end
end
```

The music channel has one owner. A parade with an available score, explicit custom or looping music, a stop request and endgame music retain priority. The music setting, mute, pause-with-game and included-track preference still apply. The spatial check runs at most four times a second when idle and ten times a second when playing. High-altitude views bypass the unit query. Several trucks share one stream and the closest eligible source sets the volume.

Each Ogg contains eight bars in 4/4 at 126 BPM. Transitions use the elapsed real time passed to LuaUI, independent of simulation speed. The player compensates for small frame timing errors. Recoil switches files on a render update, so frame rate, decoder startup and storage latency can affect the seam. Sample-accurate gapless playback has not been verified in Recoil. Returning after a complete fade starts a fresh refrain.

## Verification

For a live check, find a Band stage in traffic or mark a test truck through the gadget. Zoom in and stay for at least 50 seconds. Listen through multiple changes, then pan away. Confirm the normal playlist returns. Repeat with pause-with-game, different camera heights, a nearby second carrier and the parade.
