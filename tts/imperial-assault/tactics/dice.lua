-- Imperial Assault tactics: the dice. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible.
-- Trust: the faces are the mod's own dice table (Imperial Assault 3D's global script), as recorded in
-- tts/imperial-assault/rules-coverage.md, in the mod's face order. Our first draft from memory had the red and black
-- dice right (as sets of faces) but the blue, green, yellow and white dice wrong: see the README.
--
-- Each die has six faces. An attack face can show damage, surge and accuracy; a defence face can show block, evade and
-- dodge. A field left out is 0. Accuracy is how many spaces a ranged attack can reach.
-- Attack dice: red (damage, no accuracy), blue (long reach), green (middling), yellow (surges and accuracy).
-- Defence dice: black (block), white (evade, and the only dodge).
IATactics = IATactics or {}
local T = IATactics

T.DICE = {
  red = {kind='attack', source='mod dice table', faces={
    {damage=2}, {damage=1}, {damage=3}, {damage=3}, {damage=2, surge=1}, {damage=2}}},
  blue = {kind='attack', source='mod dice table', faces={
    {accuracy=5, damage=1}, {accuracy=3, damage=1, surge=1}, {accuracy=4, damage=2},
    {accuracy=3, damage=2}, {accuracy=2, surge=1}, {accuracy=2, damage=1}}},
  green = {kind='attack', source='mod dice table', faces={
    {accuracy=2, damage=2}, {accuracy=1, damage=1, surge=1}, {accuracy=1, damage=2},
    {accuracy=3, damage=2}, {accuracy=2, damage=1, surge=1}, {accuracy=1, surge=1}}},
  yellow = {kind='attack', source='mod dice table', faces={
    {accuracy=2, damage=1}, {accuracy=1, damage=1, surge=1}, {surge=1},
    {accuracy=2, surge=1}, {accuracy=1, damage=2}, {accuracy=1, damage=1, surge=2}}},
  black = {kind='defence', source='mod dice table', faces={
    {block=2}, {block=3}, {block=1}, {evade=1}, {block=2}, {block=1}}},
  white = {kind='defence', source='mod dice table', faces={
    {block=1, evade=1}, {block=1}, {block=1, evade=1}, {dodge=1}, {evade=1}, {}}},
}

local FIELDS = {'damage', 'surge', 'accuracy', 'block', 'evade', 'dodge'}
T.DIE_FIELDS = FIELDS

-- Roll a pool (a list of colours) with random(n), which returns a whole number from 1 to n. Dice are rolled in the
-- order given. Returns a list of {colour=, face=} so the roll can be logged, shown or replayed.
function T.rollPool(pool, random)
  local out = {}
  for i,colour in ipairs(pool) do
    local die = T.DICE[colour]
    assert(die, 'unknown die '..tostring(colour))
    local face = random(#die.faces)
    assert(type(face)=='number' and face>=1 and face<=#die.faces and face==math.floor(face), 'random must give 1 to '..#die.faces)
    out[i] = {colour=colour, face=face}
  end
  return out
end

-- Add up a roll: {damage=, surge=, accuracy=, block=, evade=, dodge=}.
function T.totals(roll)
  local t = {}
  for _,k in ipairs(FIELDS) do t[k] = 0 end
  for _,r in ipairs(roll) do
    local face = T.DICE[r.colour].faces[r.face]
    for _,k in ipairs(FIELDS) do t[k] = t[k]+(face[k] or 0) end
  end
  return t
end
