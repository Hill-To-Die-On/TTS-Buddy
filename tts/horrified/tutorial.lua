-- Horrified (Universal Monsters) lessons for the shared tutorial runner (tts/tutorial.lua), written from Buddy's own
-- rule sheet (tts/horrified/rule-sheet.md), never from the rulebook text. Practice steps use staged positions in the
-- real rules logic (tts/horrified/rules.lua): each offers a few choices, and the rules decide what happens.
-- A lesson's choices(practice) lists {label, action} for the table's buttons; try(practice, action) applies one.
HorrifiedTutorial = {}
local HTut = HorrifiedTutorial
local H, HA = Horrified, HorrifiedActions

local function item(name, colour, strength, place) return {name=name, colour=colour, strength=strength, place=place or 'Barn'} end
-- A one-Hero position with no shuffling: the Mayor, the given Monsters, people and Items where the lesson wants them.
local function position(o)
  return H.new{heroes={'mayor'}, monsters=o.monsters, shuffle=false, startItems=0, perkDeck={10905, 10910, 10903},
    at=o.at, heroItems=o.heroItems and {o.heroItems} or nil, monsterDeck=o.monsterDeck or {10800}, cards=o.cards}
end
-- The Mayor's legal actions of the given types, as labelled choices.
local function offer(types)
  return function(p)
    local out = {}
    for _,a in ipairs(HA.legal(p, 1, {noPerks=true})) do if types[a.type] then out[#out+1] = {label=a.label, action=a} end end
    return out
  end
end
local function apply(p, action) return type(action)=='table' and action.rules~=nil and HA.apply(p, 1, action) end

local lessons = {
  {id='drafted', title='Before we start',
    text="Buddy learned Horrified from the rulebook in this mod and wrote these lessons from its own notes. Its rules are still drafted: they haven't been checked in a real game yet. If anything here disagrees with the rulebook, the rulebook is right, so please tell Buddy and it will learn."},
  {id='goal', title='Winning and losing',
    text='Horrified is cooperative: you all play Heroes against the Monsters and win or lose together. You win the moment every Monster is defeated. You lose if the Terror marker reaches the skull, or if a Monster card has to be drawn and the deck is empty. After the last card is played there is one final Hero Phase.'},
  {id='turn', title='A turn',
    text="Turns go round the table. Each has two parts. In your Hero Phase you take up to your Hero's number of actions, between 3 and 5, in any order and repeating any you like. Then in the Monster Phase you draw a Monster card and the Monsters act. Perk cards can be played in anyone's Hero Phase and cost no action."},
  {id='villagers', title='Moving and guiding Villagers', hint='Guide Renfield to the Hospital',
    text="Move takes your Hero one space along a lit path, and Villagers with you can come along. Guide moves one Villager one space, into or out of your space. A Villager who reaches the place on their stand is safe: they leave and you draw a Perk. The Mayor is at the Church with Renfield, whose safe place is the Hospital next door. Get him home.",
    setup=function() return position{monsters={'dracula'}, at={heroes={'Church'}, villagers={Renfield='Church'}}} end,
    choices=offer({move=true, guide=true}),
    try=function(p, action)
      if not apply(p, action) then return false end
      if p.villagers.Renfield==nil then return true, 'correct', 'Renfield is home at the Hospital and leaves the board, and you draw a Perk card for it.' end
      return true, 'wrong', "Renfield is still out. He needs to reach the Hospital: guide him there, or take him along as you walk."
    end},
  {id='items', title='Items',
    text='Items come in three colours: red is physical, blue intellectual and yellow spiritual. Each has a strength. Pick Up takes every Item in your space for one action, and Share lets Heroes in the same space swap Items. Items also protect you: discard one per hit to stay on the board. New Items appear at the place printed on them.'},
  {id='dracula', title="Dracula's coffins", hint='Advance with red Items worth 6 or more',
    text="To beat a Monster you finish its task, then defeat it in its space. Dracula's task is to smash his four coffins: in a space with one, Advance with red Items adding up to 6 or more. With all four smashed, yellow Items worth 6 defeat him in his space. The Mayor is at the Cave beside a coffin, holding three red Items. Smash it.",
    setup=function() return position{monsters={'dracula'}, at={heroes={'Cave'}},
      heroItems={item('Pitchfork', 'red', 4), item('Knife', 'red', 3, 'Docks'), item('Shovel', 'red', 2, 'Graveyard'), item('Crucifix', 'yellow', 4, 'Church')}} end,
    choices=offer({advance=true, move=true}),
    try=function(p, action)
      if not apply(p, action) then return false end
      if p.smashed==1 then return true, 'correct', 'Smashed. The Items you used are discarded and the coffin goes onto his mat. Exactly 6 is enough, so spending as little as you can saves Items for later.' end
      return true, 'wrong', 'The coffin is here at the Cave, so stay and Advance with red Items adding up to 6 or more.'
    end},
  {id='creature', title="The Creature's boat", hint='Look at which colour comes next on the path',
    text="The Creature's task is a boat trip on his mat. At the Camp, Advance with one Item of any colour: the boat jumps to the next cross of that colour. The last cross, his lair, is blue, and then one red, one blue and one yellow Item defeat him in his space. From the start the crosses go red, yellow, then blue. Take the boat as far as you can.",
    setup=function() return position{monsters={'creature'}, at={heroes={'Camp'}},
      heroItems={item('Torch', 'red', 5), item('Garlic', 'yellow', 2, 'Inn'), item('Kite', 'blue', 1, 'Tower')}} end,
    choices=offer({advance=true}),
    try=function(p, action)
      if not apply(p, action) then return false end
      if p.boat==4 then return true, 'correct', 'The blue Item skips past the red and yellow crosses to the first blue one. Choosing the colour well saves a lot of Advances.' end
      return true, 'wrong', 'That only reaches the next cross of that colour. The first blue cross is furthest along, so a blue Item gets there in one go.'
    end},
  {id='monsters', title='The Monster Phase',
    text='Draw the top Monster card and work down it. First that many Items come out of the bag. Then the event, if its Monster is in the game. Then the strike: each Monster shown moves towards the nearest person, Heroes before Villagers, and stops when it reaches someone. If anyone is in its space it attacks one person, a Hero first, rolling the dice shown.'},
  {id='hits', title='Being hit', hint='Terror is what loses the game',
    text="Each die shows a hit, a Monster Power or a blank. A Villager hit once is defeated. A Hero who is hit can discard one Item per hit to stay on the board, or be defeated: Terror goes up one and the Hero starts again at the Hospital on their next turn. Dracula is about to attack the Mayor, who holds two Items. What will you do?",
    setup=function()
      local p = position{monsters={'dracula'}, at={heroes={'Crypt'}}, heroItems={item('Torch', 'red', 5), item('Garlic', 'yellow', 2, 'Inn')},
        monsterDeck={1}, cards={[1]={items=0, strike={'dracula'}, move=1, dice=1}}}
      p.phase = 'monster'
      return p
    end,
    choices=function() return {{label='Discard an Item to block the hit', action='block'}, {label='Keep my Items and be defeated', action='yield'}} end,
    try=function(p, action)
      if action~='block' and action~='yield' then return false end
      local terror = p.terror
      H.monsterPhase(p, {roll=function() return {'hit'} end, choose=function(kind, options) if kind=='block' then return action end return options[1] end})
      if action=='block' then return true, 'correct', "Dracula rolled a hit and you discarded your weakest Item, so the Mayor stays put and Terror doesn't rise." end
      return true, 'wrong', 'Defeated: Terror rose from '..terror..' to '..p.terror..' and the Mayor starts again at the Hospital. An Item is usually a cheap price for keeping Terror down.'
    end},
  {id='terror', title='Terror and Frenzy',
    text='Each defeated Hero or Villager moves the Terror marker up one, and at the skull you lose. One Monster is always Frenzied: when the fire symbol shows on a card, the Frenzied Monster strikes, so it can strike twice in a turn. Two cards pass the Frenzy marker on to the next Monster, and so does defeating the Frenzied one.'},
  {id='perks', title='Perks',
    text='You start with one Perk card and earn more by getting Villagers home. Play one in any Hero Phase, for free. Some move Heroes, some bring out Items, one skips the next Monster Phase, and six put a particular Monster where you like or push any Monster 3 spaces. Talk about your Perks: everything in this game is public.'},
  {id='ready', title='Ready to play',
    text="For a first game play Dracula and the Creature. Buddy can guide it: before each turn it sums up what you can do, before each Monster step it says what's coming, and it shows you its own moves before making them. You can turn that off once you're comfortable. Press Leave tutorial, then Start."},
}
Tutorial.register('horrified', lessons)

-- The current practice step's choices for the table's buttons (none once it's done or on a reading step).
function HTut.choices(t)
  local l = t and t.status=='teaching' and Tutorial.lessons[t.game][t.step]
  if not l or not l.choices or t.practiceDone or not t.practice then return {} end
  return l.choices(t.practice)
end
-- Tries the nth choice of the current practice step.
function HTut.attempt(t, n)
  local c = HTut.choices(t)[tonumber(n) or 0]
  if not c then return false end
  return Tutorial.attempt(t, c.action)
end
