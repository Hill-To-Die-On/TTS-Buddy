-- Wanted, an agenda mission of the Core campaign (agenda set For the Right Price), in Buddy's mission format
-- (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign
-- Guide (page 23) and the agenda card in the Workshop mod's deck. In our own words: numbers, ids and squares only, no
-- wording from the book or the card. Squares are on the mission's grid, maps/wanted.lua.
IAMissions = IAMissions or {}
IAMissions.wanted = {
  id = 'wanted', name = 'Wanted', campaign = 'core', kind = 'agenda mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 23 (The User\'s copy), read 12 November 2026; agenda card from the mod\'s deck',

  -- The agenda card that brings this mission in. The Imperial player buys it during the agenda step; the campaign
  -- session owns buying it. The card says it is played as a forced mission, straight away, not added to the active
  -- side missions (see the note in the report and project_memory/operations/contradictions.md).
  agenda = {set='For the Right Price', influence=4, play='forced', reward='Old Wounds',
    text='Bought for 4 influence. The heroes must play this mission next; if the Empire wins, it takes the Old Wounds reward card.'},

  map = {
    grid = 'wanted',
    areas = {'store-room', 'office'},
    objects = {
      {id='store-door', kind='door', at={'6,4 E', '6,5 E'}, locked='all'},
      {id='exit-door', kind='door', at={'11,2 S', '12,2 S'}, locked='all'},
      {id='office-door', kind='door', at={'7,9 E', '7,10 E'}, locked='all', leadsTo='office'},
      {id='terminal', kind='terminal', at='11,9'},
      {id='crate-1', kind='crate', at='2,3'}, {id='crate-2', kind='crate', at='12,8'},
    },
    points = {
      {id='entrance', kind='entrance', at='5,8'},
      {id='green', kind='deployment', colour='green', at='5,2'},
      {id='yellow', kind='deployment', colour='yellow', at='9,6'},
      {id='red', kind='deployment', colour='red', at='12,9', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'probeDroid', 'trandoshan'},
    reserved = {'ig88', 'probeDroid'},
    open = 3,
    positions = {
      probeDroid = {'1,8'},
      trandoshan = {'4,3', '1,4'},
    },
    special = 'The Imperial player puts the keycard, face down, under one Trandoshan Hunter of his choosing.',
    deal = {{tokens={'keycard'}, under={'trandoshan'}, by='imperial', secret=true, random=false}},
  },

  tokens = {
    {id='keycard', kind='objective', colour='neutral', side='imperial', carriedBy='trandoshan'},
    {id='barricade-1', kind='barricade', colour='red', side='imperial', at='11,3'},
    {id='barricade-2', kind='barricade', colour='red', side='imperial', at='12,3'},
    {id='exit', kind='objective', colour='green', side='rebel', at='11,1'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all',
      allow={['store-door']=false, ['exit-door']=false, ['office-door']=false},
      text='Every door is locked.'},
    {id='keycard', kind='carry', tokens={'keycard'}, by='hero', dropOnDefeat=true,
      text='A Trandoshan Hunter carries the keycard and drops it when defeated; a hero may then pick it up.'},
    {id='keycard-door', kind='interact', target='office-door', by='hero', carrying='keycard',
      text='A hero carrying the keycard may open the Office door.'},
    {id='incapacitated', kind='incapacitate', who='hero', actions={'move'},
      text='A hero who withdraws is incapacitated instead: one action each activation, and it must be a move.'},
    -- Switched on by Hunted Down.
    {id='terminal-exit', kind='interact', target='terminal', by='hero', test={attributes={'tech'}, successes=1}, active=false,
      text='A hero may interact with the terminal, testing Tech, to open the exit door. It shuts again at the end of the round.'},
    {id='barricades', kind='terrain', tokens={'barricade-1', 'barricade-2'}, as='blocking', active=false,
      text='The Imperial mission tokens are barricades: blocking terrain.'},
    {id='attack-barricades', kind='attackable', target='barricade', by='any', health={threatLevel=3}, defence={'black'}, active=false,
      text='Any figure may attack a barricade: health three times the threat level, one black defence die.'},
    {id='depart', kind='control', target='exit', side='rebel', how='adjacent', active=false,
      text='When every hero is on or next to the exit token, the heroes depart.'},
  },

  events = {
    {id='hunted-down', when={on='doorOpened', door='office-door'},
      text='When the Office door opens, the assassin droid strikes and the way out opens up.',
      effects={
        {kind='deploy', group='ig88', to={point='red'}, text='IG-88 deploys at the red point.'},
        {kind='deploy', group='probeDroid', to={point='yellow'}, text='The reserved Probe Droid deploys at the yellow point.'},
        {kind='threat', amount={threatLevel=1}},
        {kind='unlockDoor', door='store-door'},
        {kind='activatePoint', point='red'},
        {kind='enableRule', rule='terminal-exit'}, {kind='enableRule', rule='barricades'},
        {kind='enableRule', rule='attack-barricades'}, {kind='enableRule', rule='depart'},
        {kind='revealEnding', ending='departed'}}},
    {id='exit-opened', repeating=true,
      when={on='interacted', match={target='terminal', result='pass'}, ['if']={fired='hunted-down'}},
      text='A hero at the terminal opens the exit door.',
      effects={{kind='openDoor', door='exit-door'}}},
    {id='exit-shuts', repeating=true, when={on='endOfRound', ['if']={doorOpen='exit-door'}},
      text='At the end of the round the exit door shuts again.',
      effects={{kind='closeDoor', door='exit-door', locked='all'}}},
  },

  endings = {
    {id='departed', hidden=true, winner='rebel', when={on='heroesAt', match={target='exit'}, ['if']={fired='hunted-down'}},
      text='Every hero is on or next to the exit: the heroes depart and the Rebels win.',
      effects={}},  -- the guide prints no reward for this ending
    {id='hunted', winner='imperial', when={any={{on='endOfRound', round=6}, {on='heroesWounded'}}},
      text='Round 6 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='rewardCard', card='Old Wounds', to='imperial'}}},
  },

  rewards = {},  -- the guide prints no additional rewards for this mission

  story = {
    intro = 'A bounty hunter has tracked the heroes down, and an assassin droid waits in the wings. They must find a way out of the hunter\'s trap.',
    rebelWin = 'The heroes fight their way to the exit and leave the hunters empty handed.',
    imperialWin = 'The hunters close the trap, and the heroes carry the scars of it.',
  },
}
