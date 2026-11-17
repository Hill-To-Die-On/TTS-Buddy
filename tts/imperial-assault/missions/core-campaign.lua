-- The Imperial Assault Core campaign: its structure as data, in our own words. Read on 12 November 2026 from The
-- User's copy of the Core Campaign Guide (the campaign log on its back page, each story mission's outcomes, the
-- page each mission is on) and from the mod's mission decks (which side missions are red, green, grey or agenda).
-- Missions themselves are not drafted here: only Aftermath is (missions/aftermath.lua). Checked by
-- missions/campaign.lua; tested by test/ia-campaign.lua.
IACampaigns = IACampaigns or {}
IACampaigns.core = {
  id = 'core', name = 'Core campaign', trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide (The User\'s copy): campaign log, mission pages and end-of-mission outcomes; side mission decks from the Workshop mod',
  timePeriod = 3,           -- side mission cards must include it to be used in this campaign
  forcedThreat = 'previous', -- a forced mission uses the threat level of the mission before it

  -- The campaign log, in order. itemTiers: which Item decks the Rebel upgrade stage draws from; every stage but the
  -- finale also has an Imperial upgrade stage (an Agenda draw and spending XP).
  stages = {
    {kind='introduction', mission='aftermath', threatLevel=2, itemTiers={1}},
    {kind='side', threatLevel=2, itemTiers={1}},
    {kind='story', number=1, threatLevel=3, itemTiers={1}},
    {kind='side', threatLevel=3, itemTiers={1, 2}},
    {kind='story', number=2, threatLevel=4, itemTiers={2}},
    {kind='side', threatLevel=4, itemTiers={2}},
    {kind='side', threatLevel=4, itemTiers={2, 3}},
    {kind='story', number=3, threatLevel=5, itemTiers={3}},
    {kind='side', threatLevel=5, itemTiers={3}},
    {kind='story', number=4, threatLevel=6, itemTiers={3}},
    {kind='finale', threatLevel=6},
  },
  logNote = 'The log printed in the Campaign Guide has these eleven stages. The separate log sheet in The User\'s library (campaignlog.pdf) shows one more side mission after Story Mission 3 (threat 5, tier 3 items); the FAQ says nothing about it. Not settled.',

  -- Building the side mission deck at the start of the campaign: every red mission for the heroes in play, four green
  -- of the heroes' choice and four grey at random (kept hidden). After the introduction two are drawn and are active;
  -- after an active side mission that is not an agenda mission, one more is drawn.
  sideDeck = {red = 'one for each hero in play', green = 4, grey = 4, activeAfterIntroduction = 2, drawAfterSide = 1},

  missions = {
    aftermath = {name='Aftermath', kind='introduction', page=4, next={rebel='a-new-threat', imperial='under-siege'}},

    -- Story missions: each side's win names the next one.
    ['a-new-threat'] = {name='A New Threat', kind='story', page={24, 25}, next={rebel='imperial-hospitality', imperial='fly-solo'}},
    ['under-siege'] = {name='Under Siege', kind='story', page={26, 27}, next={rebel='imperial-hospitality',
      imperial={{mission='fly-solo', when='earlyCapture'}, {mission='imperial-hospitality'}}}},
      -- earlyCapture: the Empire secured its four capture points before the end of round 6
    ['imperial-hospitality'] = {name='Imperial Hospitality', kind='story', page={28, 29}, next={rebel='incoming', imperial='drawn-in'}},
    ['fly-solo'] = {name='Fly Solo', kind='story', page={30, 31}, next={rebel='incoming', imperial='drawn-in'}},
    incoming = {name='Incoming', kind='story', page={32, 33}, next={rebel='chain-of-command', imperial='the-source'}, forced={imperial='captured'}},
    ['drawn-in'] = {name='Drawn In', kind='story', page={34, 35}, next={rebel='chain-of-command', imperial='the-source'}, forced={imperial='captured'}},
    ['chain-of-command'] = {name='Chain of Command', kind='story', page={36, 37}, next={rebel='last-stand', imperial='desperate-hour'}},
    ['the-source'] = {name='The Source', kind='story', page={38, 39}, next={rebel='last-stand', imperial='desperate-hour'}},

    -- The finales: whoever wins the finale wins the campaign.
    ['last-stand'] = {name='Last Stand', kind='finale', page={40, 41}},
    ['desperate-hour'] = {name='Desperate Hour', kind='finale', page={42, 43}},

    -- Forced: played straight after the mission that calls for it.
    captured = {name='Captured', kind='forced', page=5},

    -- Side missions, by the deck their card is in; a red one belongs to the hero named (read from the side mission
    -- cards, campaign/cards.lua).
    brushfire = {name='Brushfire', kind='side', deck='red', hero='fenn', page=6},
    temptation = {name='Temptation', kind='side', deck='red', hero='diala', page=7},
    ['high-moon'] = {name='High Moon', kind='side', deck='red', hero='jyn', page=8},
    indebted = {name='Indebted', kind='side', deck='red', hero='gaarkhan', page=9},
    ['loose-cannon'] = {name='Loose Cannon', kind='side', deck='red', hero='mak', page=10},
    ['friends-of-old'] = {name='Friends of Old', kind='side', deck='red', hero='gideon', page=11},
    ['sorry-about-the-mess'] = {name='Sorry About the Mess', kind='side', deck='green', page=12},
    homecoming = {name='Homecoming', kind='side', deck='green', page=13},
    ['the-spice-job'] = {name='The Spice Job', kind='side', deck='green', page=14},
    ['target-of-opportunity'] = {name='Target of Opportunity', kind='side', deck='green', page=15},
    ['vipers-den'] = {name='Viper\'s Den', kind='side', deck='grey', page=16},
    ['a-simple-task'] = {name='A Simple Task', kind='side', deck='grey', page=17},
    ['generous-donations'] = {name='Generous Donations', kind='side', deck='grey', page=18},
    ['luxury-cruise'] = {name='Luxury Cruise', kind='side', deck='grey', page=19},
    -- Agenda missions: the Imperial player buys them with influence. Means of Production and Breaking Point then sit
    -- among the active side missions; Impounded and Wanted are forced missions, played straight away (their agenda cards).
    ['means-of-production'] = {name='Means of Production', kind='side', deck='agenda', agendaSet='Imperial Industry', page=20},
    ['breaking-point'] = {name='Breaking Point', kind='side', deck='agenda', agendaSet='Retaliation', page=21},
    impounded = {name='Impounded', kind='side', deck='agenda', agendaSet='Agents of the Empire', page=22},
    wanted = {name='Wanted', kind='side', deck='agenda', agendaSet='For the Right Price', page=23},
  },

  -- Practice missions: played on their own, never a stage of the campaign log, and nothing carries over. The mission
  -- picker may offer them (offer), and a guided first game may use them (guided). The Tutorial is the Learn to Play's
  -- first mission; the mod keeps its card in the Core story deck beside Aftermath (missions/tutorial.lua).
  practice = {
    tutorial = {mission='tutorial', name='Tutorial', kind='practice', source='Learn to Play, page 4', offer=true,
      guided=true, card='Tutorial', deck='Story Cards', heroes={'fenn', 'diala', 'gaarkhan', 'jyn'}},
  },

  open = {
    'the extra side mission on the separate log sheet (logNote)',
    'the FAQ corrects seven Core missions (Indebted, Luxury Cruise, Means of Production, Under Siege, Drawn In, Chain of Command, Temptation); apply when each is drafted',
  },
}
