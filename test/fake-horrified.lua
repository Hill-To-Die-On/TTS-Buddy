-- The unpacked Universal Monsters table of the Horrified mod, built on the fake TTS (test/fake-tts.lua) from the
-- profile: board, figures, villagers, markers, dice, mats, badges, both decks and the item bag with its 60 tokens.
-- Positions are the ones measured live. opts.monsterOrder and opts.perkOrder set the physical deck orders (top first);
-- opts.bagOrder the order of the tokens in the bag.
function FakeTTS.horrified(P, D, opts)
  opts = opts or {}
  opts.players = opts.players or {{color='Blue', host=true}}
  local W = FakeTTS.new(opts)
  local function at(x, z, y) return {x=x, y=y or 1, z=z} end
  W.make{guid=P.board.guid, type='Tile', name='Custom_Tile', pos=at(0, 0, 0), rot={x=0, y=180, z=0}, locked=true}
  W.xml = '<Panel id="startGamePanel"><Button id="startGameBtn" onClick="globalStartGameU" text="Start Game" /></Panel>'
  local tokens = {}
  if not opts.noItems then
    for i,t in ipairs(P.itemTokens) do tokens[i] = {guid=t.guid, name=t.name, description=t.place, type='Tile'} end
    if opts.bagOrder then local out = {} for i,k in ipairs(opts.bagOrder) do out[i] = tokens[k] end tokens = out end
  end
  W.make{guid=P.items.bag.guid, type='Bag', name='Custom_Model_Bag', pos=at(-19.01, 15.98, 1.8), contents=tokens}
  W.make{guid=P.items.discard.guid, type='Bag', name='Custom_Model_Bag', pos=at(-14.77, 18.5, 0.43), contents={}}
  W.make{guid=P.villagerDiscard.guid, type='Bag', name='Custom_Model_Bag', pos=at(18.4, 16.28, 0.95), contents={}}
  local monsterIds, perkIds = opts.monsterOrder, opts.perkOrder
  if not monsterIds then monsterIds = {} for id=10800,10829 do monsterIds[#monsterIds+1] = id end end
  if not perkIds then perkIds = {} for id=10900,10919 do perkIds[#perkIds+1] = id end end
  if not opts.noMonsterDeck then W.make{guid=P.decks.monster.guid, type='Deck', cards=monsterIds, pos=at(-1.06, 19.07, 0.17), rot={x=0, y=180, z=180}} end
  W.make{guid=P.decks.perk.guid, type='Deck', cards=perkIds, pos=at(1.54, 19.15, 0.12), rot={x=0, y=180, z=180}}
  W.make{guid=P.spots.monsterDiscard.guid, type='Card', cardId=1, pos=at(P.spots.monsterDiscard.x, P.spots.monsterDiscard.z, 0.01), locked=true}
  W.make{guid=P.spots.perkDiscard.guid, type='Card', cardId=2, pos=at(P.spots.perkDiscard.x, P.spots.perkDiscard.z, 0.01), locked=true}
  local t0 = P.terrorTrack[1]
  W.make{guid=P.markers.terror.guid, type='Tileset', name='Figurine_Custom', pos=at(t0.x, t0.z, 0.18)}
  W.make{guid=P.markers.frenzy.guid, type='Tileset', name='Figurine_Custom', pos=at(0.28, 22.18, 0.08)}
  for k,g in ipairs(P.dice.guids) do local d = P.spots.dice[k]; W.make{guid=g, type='Dice', name='Custom_Dice', pos=at(d.x, d.z, 0.33)} end
  local badges = {Red={29.44,-28.13}, Yellow={-3.12,-28.21}, Green={-29.26,-28.24}, Blue={-40.74,-18.89}, Purple={-40.79,11.37}, Pink={41.25,11.63}, Orange={41.07,-19.36}}
  W.badges = badges
  for colour,s in pairs(P.seats) do
    if s.badge then local b = badges[colour]; W.make{guid=s.badge, type='Card', cardId=3, pos=at(b[1], b[2], 0.01), locked=true} end
    if s.hero then W.addHand(colour, {x=s.hand.x, y=3, z=s.hand.z, rotY=0, sx=6, sz=3}) end
  end
  for name,h in pairs(P.heroes) do
    local colour
    for c,s in pairs(P.seats) do if s.hero==name then colour = c end end
    local b = badges[colour]
    W.make{guid=h.figure, type='Tileset', name='Figurine_Custom', nickname=h.name, pos=at(b[1]*0.9, b[2]*0.9)}
  end
  local mats = {['613d1e']={-21.28,28.24}, ['42fc89']={-14.28,28.29}, ['6e09f6']={-7.42,28.14}, ['70226e']={7.37,28.21}, ['c89da1']={14.46,28.31}, ['f4adee']={21.76,28.13}}
  for g,p in pairs(mats) do W.make{guid=g, type='Card', cardId=4, pos=at(p[1], p[2], 0.01), locked=true} end
  for _,m in pairs(P.monsters) do local p = mats[m.mat] or {0, 26}; W.make{guid=m.figure, type='Tileset', name='Figurine_Custom', nickname=m.name, pos=at(p[1], p[2]-3)} end
  for k,v in ipairs(P.villagers) do W.make{guid=v.guid, type='Tileset', name='Figurine_Custom', nickname=v.name, description=v.safe, pos=at(24+k, 22)} end
  for k,g in ipairs(P.monsterTokens.coffins.guids) do W.make{guid=g, type='Tile', name='Custom_Token', pos=at(-21.76+k, 24, 0.05)} end
  return W
end
