-- Imperial Assault Core Box: campaign card data in our own words and numbers (ids, costs, tiers, one-line summaries).
-- Read on 12 November 2026 from the Workshop mod's cached card sheets (viewed only; crops in The User's library, TTS Buddy\cards).
-- Card effects in play belong to tactics/. Checked by test/ia-campaign-cards.lua.
IACampaignCards = IACampaignCards or {}
IACampaignCards.core = {
  source = 'Imperial Assault Core Box card sheets cached from the Workshop mod', read = '2026-11-12',

  -- Item cards by tier. kind: ranged, melee, armour, equipment, modification.
  -- Costs are in credits as printed at the bottom of each card.
  items = {
    -- Tier I
    {id='portableMedkit',   name='Portable Medkit',   tier=1, cost=450, kind='equipment',    summary='After resting, depletes to heal the wearer or a neighbour for 3 damage and 1 strain.'},
    {id='survivalGear',     name='Survival Gear',     tier=1, cost=250, kind='equipment',    summary='Once per round rerolls one die on a strength test; difficult terrain costs no extra movement.'},
    {id='combatCoat',       name='Combat Coat',       tier=1, cost=500, kind='armour',       summary='Light armour: +2 Health; defending, may turn evade results into block results.'},
    {id='marksmanBarrel',   name='Marksman Barrel',   tier=1, cost=300, kind='modification', summary='Ranged barrel attachment: +2 Accuracy.'},
    {id='extendedHaft',     name='Extended Haft',     tier=1, cost=300, kind='modification', summary='Melee balance attachment: gives Reach, or Pierce 1 if the weapon already has Reach.'},
    {id='balancedHilt',     name='Balanced Hilt',     tier=1, cost=300, kind='modification', summary='Melee balance attachment: exhaust while attacking for +1 surge.'},
    {id='armoredGauntlets', name='Armored Gauntlets', tier=1, cost=300, kind='melee',        summary='Fist, green and yellow dice; surge options for Stun, +2 damage, Cleave 1 or Pierce 1.'},
    {id='vibroblade',       name='Vibroblade',        tier=1, cost=300, kind='melee',        summary='Blade, two green dice; surge options for Bleed, +1 damage or Cleave 2.'},
    {id='tacticalDisplay',  name='Tactical Display',  tier=1, cost=300, kind='modification', summary='Ranged sights attachment: exhaust while attacking for +1 surge.'},
    {id='dl44',             name='DL-44',             tier=1, cost=500, kind='ranged',       summary='Pistol, blue and yellow dice; surge options for +2 damage or +1 damage with +2 Accuracy.'},
    {id='e11',              name='E-11',              tier=1, cost=400, kind='ranged',       summary='Rifle, blue and green dice; surge options for +2 damage or +2 Accuracy.'},
    {id='dh17',             name='DH-17',             tier=1, cost=200, kind='ranged',       summary='Pistol, green and yellow dice; surge options for +2 Accuracy or +1 damage with Pierce 1.'},

    -- Tier II
    {id='spreadBarrel',     name='Spread Barrel',     tier=2, cost=300, kind='modification', summary='Ranged barrel attachment: exhaust against a target within 3 spaces for +1 damage.'},
    {id='t21',              name='T-21',              tier=2, cost=900, kind='ranged',       summary='Heavy blaster, two green and one yellow die; surge options for Stun, Pierce 2 or +3 Accuracy.'},
    {id='deathhammer',      name='434 "Deathhammer"', tier=2, cost=600, kind='ranged',       summary='Pistol, blue and red dice; +1 damage always; surge options for +2 Accuracy or +1 damage.'},
    {id='a280',             name='A280',              tier=2, cost=600, kind='ranged',       summary='Rifle, blue and green dice; +1 Accuracy always; surge options for +2 damage or Pierce 2.'},
    {id='overcharger',      name='Overcharger',       tier=2, cost=300, kind='modification', summary='Ranged energy attachment: depletes on declaring an attack to remove one defence die.'},
    {id='slicingTools',     name='Slicing Tools',     tier=2, cost=250, kind='equipment',    summary='Rerolls one die on a tech test; action to test against an adjacent droid, stunning and hurting it.'},
    {id='vibroKnucklers',   name='Vibro Knucklers',   tier=2, cost=400, kind='melee',        summary='Fist and blade, green and yellow dice; surge options for Cleave 2, +2 damage or Pierce 2 with Bleed.'},
    {id='bd1VibroAx',       name='BD-1 Vibro-Ax',     tier=2, cost=600, kind='melee',        summary='Staff blade, red and green dice, with Reach; surge options for +1 damage with Bleed or Cleave 2.'},
    {id='combatCoat2',      name='Combat Coat',       tier=2, cost=500, kind='armour',       summary='Light armour: +2 Health; defending, may turn evade results into block results (same card as tier I).'},
    {id='extraAmmunition',  name='Extra Ammunition',  tier=2, cost=300, kind='equipment',    summary='Exhaust to reroll one attack die when attacking with a ranged weapon.'},
    {id='highImpactGuard',  name='High-Impact Guard', tier=2, cost=500, kind='modification', summary='Melee impact attachment: exhaust while defending for +1 block; surge option for +2 damage.'},
    {id='laminateArmor2',   name='Laminate Armor',    tier=2, cost=700, kind='armour',       summary='Medium armour: +3 Health; exhaust while defending for +1 block.'},

    -- Tier III
    {id='disruptionCell',   name='Disruption Cell',   tier=3, cost=600,  kind='modification', summary='Ranged energy attachment: +2 Accuracy; on declaring an attack swaps one die for a red die.'},
    {id='dxr6',             name='DXR-6',             tier=3, cost=1000, kind='ranged',       summary='Disruptor rifle, two red dice; +6 Accuracy always; surge options for +2 damage or Pierce 2.'},
    {id='forcePike',        name='Force Pike',        tier=3, cost=1100, kind='melee',        summary='Staff with Reach, red and two yellow dice; surge options for +1 damage (twice) or Stun.'},
    {id='laminateArmor3',   name='Laminate Armor',    tier=3, cost=700,  kind='armour',       summary='Medium armour: +3 Health; exhaust while defending for +1 block (same card as tier II).'},
    {id='personalShields',  name='Personal Shields',  tier=3, cost=550,  kind='equipment',    summary='Depletes while defending for +5 block.'},
    {id='combatKnife',      name='Combat Knife',      tier=3, cost=500,  kind='equipment',    summary='Strain-cost action: exhaust to roll a green die against an adjacent enemy and deal its damage.'},
    {id='combatVisor',      name='Combat Visor',      tier=3, cost=350,  kind='equipment',    summary='Rerolls one die on a perception test; strain-cost use while attacking for +2 Accuracy.'},
    {id='pulseCannon',      name='Pulse Cannon',      tier=3, cost=1200, kind='ranged',       summary='Rifle, blue, green and yellow dice; surge options for +2 damage, Pierce 1 or +2 Accuracy.'},
    {id='sportingBlaster',  name='Sporting Blaster',  tier=3, cost=900,  kind='ranged',       summary='Pistol, blue and two yellow dice; surge options for Stun, +1 damage, Pierce 2 or +2 Accuracy.'},
    {id='telescopingSights',name='Telescoping Sights',tier=3, cost=400,  kind='modification', summary='Ranged sights attachment: two-action use to become Focused, then attack.'},
    {id='reinforcedHelmet', name='Reinforced Helmet', tier=3, cost=300,  kind='equipment',    summary='Helmet (one per hero): exhaust while defending to make the attacker reroll one die of your choice.'},
    {id='shockEmitter',     name='Shock Emitter',     tier=3, cost=500,  kind='modification', summary='Melee impact attachment: exhaust while attacking for +1 damage; surge option for Stun.'},
  },

  -- Supply deck (12 cards). count = copies in the deck. No credit cost is printed on these.
  supply = {
    {id='emergencyMedpac', name='Emergency Medpac', count=2, summary='Discarded after resting: you or a neighbour heals 5 damage.'},
    {id='bactaInfusion',   name='Bacta Infusion',   count=2, summary='Discarded in your activation: you or a neighbour heals 3 damage and may drop harmful conditions.'},
    {id='adrenalStim',     name='Adrenal Stim',     count=2, summary='Discarded in your activation: you or a neighbour heals 3 strain and becomes Focused.'},
    {id='shockGrenade',    name='Shock Grenade',    count=2, summary='Action, range 3: a yellow die of damage to everyone near the target space, and they are Stunned; then discarded.'},
    {id='c22FragGrenade',  name='C22 Frag Grenade', count=1, summary='Action, range 3: a red die of damage to every figure and object near the target space; then discarded.'},
    {id='valuableGoods',   name='Valuable Goods',   count=1, summary='Discarded at the end of the mission for 100 credits.'},
    {id='troopData',       name='Troop Data',       count=1, summary='Intel: when drawn, reveals the Imperial hand and reserve of Deployment cards, then is discarded.'},
    {id='c1Comlink',       name='C1 Comlink',       count=1, summary='Discarded at the start of a round to exhaust a regular Deployment card of the Imperial player.'},
  },

  -- Reward cards (18 in the box, 15 different). side: who it helps. kind: item if it is an Item card, else ability.
  -- start = the two cards a hero may begin the campaign with.
  rewards = {
    {id='heroic',                  name='Heroic',                  kind='ability', side='rebel',    count=3, start='heroic',    summary='+3 Health; one hero claims a second activation token each mission and passes spares on.'},
    {id='legendary',               name='Legendary',               kind='ability', side='rebel',    count=2, start='legendary', summary='+10 Health and a second activation token every mission.'},
    {id='adrenalImplant',          name='Adrenal Implant',         kind='item',    side='rebel',    summary='Accessory: after resting, exhaust to become Focused.'},
    {id='shadowSuit',              name='Shadow Suit',             kind='item',    side='rebel',    summary='Light armour with +1 evade; lets the hero Ambush enemies who can see them.'},
    {id='shuYensLightsaber',       name='Shu Yen\'s Lightsaber',   kind='item',    side='rebel',    summary='Lightsaber blade, blue and red dice; Pierce 3, or +1 damage with Cleave 2; Foresight hurts the attacker.'},
    {id='alliedOperations',        name='Allied Operations',       kind='ability', side='rebel',    summary='Allies cost 2 less to deploy.'},
    {id='fearlessLeader',          name='Fearless Leader',         kind='ability', side='rebel',    summary='Rebel Troopers cost 2 less to deploy; Command also heals the target 1 strain.'},
    {id='lifeDebt',                name='Life Debt',               kind='ability', side='rebel',    summary='Gain Focus after a nearby ally takes a heavy hit from an attack.'},
    {id='peacemaker',              name='Peacemaker',              kind='ability', side='rebel',    summary='Strain-cost interrupt: hit back at an enemy who just attacked you.'},
    {id='rebelRecon',              name='Rebel Recon',             kind='ability', side='rebel',    summary='A hero drawing a Supply card draws two, keeps one and bottoms the other.'},
    {id='veteranProwess',          name='Veteran Prowess',         kind='ability', side='rebel',    summary='Havoc Shot gains +1 damage; after resting, exhaust to heal 2 damage.'},
    {id='specialOperations',       name='Special Operations',      kind='ability', side='imperial', summary='Leader-only attachment: action to raise threat by 1.'},
    {id='imperialIndustryReward',  name='Imperial Industry',       kind='ability', side='imperial', summary='Group attachment: figures gain surge options for Stun, +1 damage, healing 2 or 2 extra movement points.'},
    {id='supplyDeficit',           name='Supply Deficit',          kind='ability', side='imperial', summary='Each mission the heroes may spend 100 credits, or every hero suffers 2 strain.'},
    {id='oldWounds',               name='Old Wounds',              kind='ability', side='imperial', summary='A wounded hero attacks with -1 damage.'},
  },

  -- Hero class decks (9 cards each). cost = XP; 0 for the starting weapon (no XP printed).
  -- item = weapon kind when the card is an Item card.
  heroClasses = {
    fenn = {
      {id='adrenalineRush',    name='Adrenaline Rush',    cost=2, summary='After an attack on you, exhaust: if you took damage, a strength test heals 3 strain.'},
      {id='infantryRifle',     name='Infantry Rifle',     cost=0, item='ranged', summary='Starting rifle, blue and green dice; surge options for +1 damage or +1 Accuracy.'},
      {id='rebelElite',        name='Rebel Elite',        cost=4, summary='+3 Health and +1 Endurance; Havoc Shot gets Blast 2 instead of Blast 1.'},
      {id='superiorPositioning', name='Superior Positioning', cost=4, summary='Action and strain: move up to your Speed and become Focused; while Focused you gain +1 block defending.'},
      {id='suppressiveFire',   name='Suppressive Fire',   cost=3, summary='After Havoc Shot, spend 1 strain: each figure hurt takes 1 more damage or becomes Stunned.'},
      {id='tacticalMovement',  name='Tactical Movement',  cost=1, summary='At activation start, exhaust to give you or a friend within 3 spaces 2 movement points.'},
      {id='takeCover',         name='Take Cover',         cost=1, summary='Spend 1 strain when attacked: add a white die to your defence.'},
      {id='trenchFighter',     name='Trench Fighter',     cost=3, summary='Exhaust when attacking within 3 spaces for +2 damage.'},
      {id='weaponExpert',      name='Weapon Expert',      cost=2, summary='Spend 1 strain while attacking for Pierce 1 and +2 Accuracy.'},
    },
    gaarkhan = {
      {id='brutalCleave',      name='Brutal Cleave',      cost=4, summary='Spend 1 strain after a melee attack: attack a second figure next to the first target.'},
      {id='ferocity',          name='Ferocity',           cost=2, summary='Attacking while Focused swaps a green die for a red die and adds a surge option for Cleave 1.'},
      {id='rampage',           name='Rampage',            cost=3, summary='After Charge, every adjacent enemy takes 1 damage.'},
      {id='staggeringBlow',    name='Staggering Blow',    cost=2, summary='Spend 1 strain after an attack: a target that took 3 or more damage is Stunned.'},
      {id='unstoppable',       name='Unstoppable',        cost=4, summary='+1 Endurance and +1 Speed; +2 damage on your attacks while wounded.'},
      {id='vibroAx',           name='Vibro-Ax',           cost=0, item='melee', summary='Starting blade, red and yellow dice; surge options for Pierce 1 or Cleave 1.'},
      {id='viciousStrike',     name='Vicious Strike',     cost=3, summary='Spend 1 strain when declaring a melee attack for +1 damage.'},
      {id='wookieeLoyalty',    name='Wookiee Loyalty',    cost=1, summary='Exhaust when you or a neighbour defends for +1 block.'},
      {id='wookieeFortitude',  name='Wookiee Fortitude',  cost=1, summary='Spend 1 strain in your activation to heal 2 damage or discard a condition.'},
    },
    diala = {
      {id='artOfMovement',     name='Art of Movement',    cost=3, summary='+1 Speed; difficult terrain and enemy-occupied spaces cost no extra movement.'},
      {id='battleMeditation',  name='Battle Meditation',  cost=2, summary='When you rest in your activation, pass a perception test to Focus yourself or a friend.'},
      {id='dancingWeapon',     name='Dancing Weapon',     cost=4, summary='Action and strain: make a ranged attack with a melee weapon, adding a blue die and a surge for +2 Accuracy and +1 damage.'},
      {id='defensiveStance',   name='Defensive Stance',   cost=2, summary='Foresight gives +1 block; after an attack that dealt you no damage you become Focused.'},
      {id='forceAdept',        name='Force Adept',        cost=1, summary='Spend 1 strain to let you or a friend reroll a die; exhaust on a strength or tech test to add a blue die.'},
      {id='forceThrow',        name='Force Throw',        cost=1, summary='Spend 2 strain: pass a perception test to push a small figure within 3 spaces 3 spaces, hurting it if hostile.'},
      {id='plasteelStaff',     name='Plasteel Staff',     cost=0, item='melee', summary='Starting staff, green and yellow dice, with Reach; surge options for Stun or +1 damage.'},
      {id='snapKick',          name='Snap Kick',          cost=3, summary='Exhaust after a melee attack: roll a green die and an adjacent enemy takes that much damage.'},
      {id='wayOfTheSarlacc',   name='Way of the Sarlacc', cost=4, summary='Action and 2 strain: one melee attack against each adjacent enemy.'},
    },
    jyn = {
      {id='cheapShot',         name='Cheap Shot',         cost=2, summary='Quick Draw gains +1 damage and a surge option for Stun.'},
      {id='getCocky',          name='Get Cocky',          cost=3, summary='Exhaust after an attack that defeats its target: heal 2 strain or become Focused.'},
      {id='gunslinger',        name='Gunslinger',         cost=3, summary='Pistol attacks may use surges from any pistol you brought; spend 1 strain for +1 surge.'},
      {id='quickAsAWhip',      name='Quick As A Whip',    cost=1, summary='After an attack on you, you may move 1 space.'},
      {id='rollWithIt',        name='Roll With It',       cost=2, summary='Spend 1 strain when attacked for +1 block, and you may turn blocks into evades.'},
      {id='sidewinder',        name='Sidewinder',         cost=4, summary='After your attack you may move up to 2 spaces.'},
      {id='smugglersLuck',     name='Smuggler\'s Luck',   cost=1, extraItemDraw=1, summary='Exhaust to reroll any dice on an attribute test or to swap a drawn Supply card; draw an extra Item card at the Rebel upgrade.'},
      {id='trickShot',         name='Trick Shot',         cost=4, summary='Spend 1 strain before a ranged attack to trace line of sight from any space within 3.'},
      {id='vintageBlaster',    name='Vintage Blaster',    cost=0, item='ranged', summary='Starting pistol, two green dice; surge options for +1 damage or +1 Accuracy.'},
    },
    gideon = {
      {id='airOfCommand',      name='Air of Command',     cost=2, summary='+2 Health; Command may target any friend in your line of sight.'},
      {id='calledShot',        name='Called Shot',        cost=1, summary='Exhaust when you or a friend attacks a target you can see for +1 surge.'},
      {id='forTheCause',       name='For the Cause!',     cost=3, summary='Spend 1 strain when a friend within 3 spaces declares an attack: that friend becomes Focused.'},
      {id='hammerAndAnvil',    name='Hammer and Anvil',   cost=4, summary='Action and 2 strain: you and a friend both attack one target, and the second attack faces no defence dice.'},
      {id='holdoutBlaster',    name='Holdout Blaster',    cost=0, item='ranged', summary='Starting pistol, blue and yellow dice; surge option for Pierce 2.'},
      {id='masterstroke',      name='Masterstroke',       cost=4, summary='Exhaust after Command to perform another Command free of action and strain.'},
      {id='militaryEfficiency',name='Military Efficiency',cost=1, summary='Exhaust to turn one damage result into a surge when attacking, or one block into an evade when defending.'},
      {id='mobileTactician',   name='Mobile Tactician',   cost=2, summary='After Command you gain 2 movement points.'},
      {id='rallyingShout',     name='Rallying Shout',     cost=3, summary='Exhaust in your activation: another hero you can see heals 2 strain.'},
    },
    mak = {
      {id='decoy',             name='Decoy',              cost=4, summary='Deplete when you are attacked: it misses, you may relocate within 3 spaces, become Focused and attack.'},
      {id='disengage',         name='Disengage',          cost=1, summary='Spend 1 strain when an enemy comes within 3 spaces: gain 3 movement points.'},
      {id='execute',           name='Execute',            cost=3, summary='Heal 1 strain after defeating a target; on Ambush spend 1 strain to strip white defence dice.'},
      {id='expertise',         name='Expertise',          cost=3, summary='After you interact, spend 1 strain for one extra action this activation.'},
      {id='jeswandiTraining',  name='Jeswandi Training',  cost=2, summary='+2 Health; exhaust after an enemy within 3 spaces attacks to become Focused.'},
      {id='longblaster',       name='Longblaster',        cost=0, item='ranged', summary='Starting rifle, two blue dice; surge options for +1 damage or Pierce 1.'},
      {id='noEscape',          name='No Escape',          cost=4, summary='Spend 2 strain after an attack that left its target alive: become Focused, then attack the same target again.'},
      {id='supplyNetwork',     name='Supply Network',     cost=1, summary='Exhaust to peek at the top Supply card via a perception test; deplete with an action to draw one.'},
      {id='targetAcquired',    name='Target Acquired',    cost=2, summary='Spend 1 strain before an attack: figures do not block line of sight and gain +2 Accuracy.'},
    },
  },

  -- Imperial class decks (9 cards each). cost = XP; 0 means the free basic card (no XP printed).
  imperialClasses = {
    militaryMight = {name='Military Might', cards={
      {id='assaultArmor',   name='Assault Armor',   cost=2, summary='Attachment: +2 Health and exhaust to reroll one black die when defending.'},
      {id='combatMedic',    name='Combat Medic',    cost=1, summary='Spend 1 threat at the end of a Trooper activation: it and neighbouring Imperials heal 2 damage.'},
      {id='combatVeterans', name='Combat Veterans', cost=4, summary='Trooper attachment: +1 block defending; +2 Accuracy and +1 damage attacking.'},
      {id='endlessRanks',   name='Endless Ranks',   cost=2, summary='Troopers cost 1 less to deploy.'},
      {id='riotGrenades',   name='Riot Grenades',   cost=1, summary='Trooper attachment: exhaust to hit an area for 1 strain unless a perception test is passed.'},
      {id='shockAndAwe',    name='Shock and Awe',   cost=4, summary='Builds strain tokens each round (more for threat); spend them for +1 damage on Imperial attacks.'},
      {id='shockTroopers',  name='Shock Troopers',  cost=3, summary='Imperial Troopers attacking within 2 spaces gain +1 surge.'},
      {id='showOfForce',    name='Show of Force',   cost=0, summary='Basic card: exhaust when an Imperial declares an attack to make it Focused.'},
      {id='sustainedFire',  name='Sustained Fire',  cost=3, summary='After an Imperial attack, exhaust to attack again; then the attacker is Stunned.'},
    }},
    technologicalSuperiority = {name='Technological Superiority', cards={
      {id='adaptiveWeapons',    name='Adaptive Weapons',    cost=4, summary='Imperial attackers may swap one die in their pool for another attack die of choice.'},
      {id='arcBlasters',        name='Arc Blasters',        cost=3, summary='Attachment: ranged attacks stun survivors who fail a strength test; ranged surge for +1 damage and Blast 1.'},
      {id='cloakingDevice',     name='Cloaking Device',     cost=3, summary='Trooper or Droid attachment: add one white die to defence.'},
      {id='experimentalArms',   name='Experimental Arms',   cost=0, summary='Basic attachment: may take +1 surge when attacking, then suffer 1 damage after the attack.'},
      {id='failsafe',           name='Failsafe',            cost=2, summary='Spend 2 threat when an Imperial would be killed: it survives on 1 damage and gains 3 movement points.'},
      {id='hiddenDetonators',   name='Hidden Detonators',   cost=2, summary='Spend 1 threat at round end: an Imperial explodes for 2 damage to all neighbours and is defeated.'},
      {id='jetpacks',           name='Jetpacks',            cost=1, summary='Trooper attachment: gains Mobile.'},
      {id='superiorAugments',   name='Superior Augments',   cost=4, summary='Groups with an attachment get +1 Speed and +1 damage when attacking.'},
      {id='technicalSupport',   name='Technical Support',   cost=1, summary='Imperial Droids get +1 Speed and an action to cleanse, Focus or heal a neighbour.'},
    }},
    subversiveTactics = {name='Subversive Tactics', cards={
      {id='executioner',     name='Executioner',     cost=3, summary='Spend 1 threat when attacking a hero: up to +3 damage, 1 for each strain the hero has suffered.'},
      {id='exploitWeakness', name='Exploit Weakness', cost=2, summary='After a hero rests, exhaust to let an Imperial move or attack that hero.'},
      {id='heavyPressure',   name='Heavy Pressure',   cost=2, summary='Exhaust when a hero would take damage from an attack: they take that much strain instead.'},
      {id='noQuarter',       name='No Quarter',       cost=4, summary='Imperial attacks on a hero with 2 or more strain gain +1 surge.'},
      {id='oppression',      name='Oppression',       cost=4, summary='When a hero with 2 or more strain attacks, the defender gets +1 evade.'},
      {id='preyUponDoubt',   name='Prey Upon Doubt',  cost=0, summary='Basic card: when a Rebel attacks, exhaust to make them take 1 strain or give +1 evade to the defender.'},
      {id='savageWeaponry',  name='Savage Weaponry',  cost=1, summary='Attachment: Pierce 1 and a surge option for Bleed.'},
      {id='surgicalStrike',  name='Surgical Strike',  cost=1, summary='After an Imperial attack, exhaust to hit the target for 1 strain and 1 damage.'},
      {id='wearyTarget',     name='Weary Target',     cost=3, summary='At round end a hero below their Endurance in strain suffers 2 strain.'},
    }},
  },

  -- Core agenda sets, 3 cards each (six, so a Core-only campaign uses them all). type: side, forced, ongoing, secret, once.
  -- influence is the cost in influence. mission is the kebab-case mission the card plays (side/forced only).
  -- reward is a reward card id; rewardNote covers a reward that is not a reward card.
  agendaSets = {
    {id='agentsOfTheEmpire', name='Agents of the Empire', cards={
      {id='imperialInformants', name='Imperial Informants', cost=1, type='secret',  summary='Secret: at round end in any mission, raise threat by the threat level, then discard or reshuffle.'},
      {id='trackingBeacon',     name='Tracking Beacon',     cost=1, type='ongoing', summary='Each Imperial upgrade stage the heroes may pay 300 credits to remove it; if not, the Empire draws an extra agenda.'},
      {id='impounded',          name='Impounded',           cost=4, type='forced',  mission='impounded', reward='specialOperations', summary='Forces the Impounded mission (Corellia); rewards Special Operations.'},
    }},
    {id='forTheRightPrice', name='For the Right Price', cards={
      {id='hiredHelp',       name='Hired Help',       cost=1, type='secret',  summary='Secret: at mission setup, spend 1 influence to cut Hunter group deployment cost by 2 and reinforcement by 1.'},
      {id='highValueTarget', name='High-Value Target', cost=2, type='ongoing', summary='When a hero is defeated, deplete to raise threat by the threat level.'},
      {id='wanted',          name='Wanted',           cost=4, type='forced',  mission='wanted', reward='oldWounds', summary='Forces the Wanted mission (Nal Hutta); rewards Old Wounds.'},
    }},
    {id='imperialDiscipline', name='Imperial Discipline', cards={
      {id='impendingDoom',      name='Impending Doom',      cost=1, type='secret',  summary='Secret: when a hero becomes wounded, up to 2 Imperials become Focused.'},
      {id='tacticalManeuvering',name='Tactical Maneuvering',cost=1, type='secret',  summary='Secret: at round end, up to 3 Imperials each make a move.'},
      {id='fireAtWill',         name='Fire at Will',        cost=2, type='ongoing', summary='After an activation, deplete to give an Imperial Trooper a free attack with +1 surge.'},
    }},
    {id='imperialIndustry', name='Imperial Industry', cards={
      {id='interrogationProtocol', name='Interrogation Protocol', cost=1, type='secret',  summary='Secret: after a Droid hurts someone, they also take 1 strain and are Stunned and Bleeding.'},
      {id='restorativeSupplies',   name='Restorative Supplies',   cost=2, type='ongoing', summary='At round end, deplete to roll 2 red dice and heal an Imperial by the damage rolled.'},
      {id='meansOfProduction',     name='Means of Production',    cost=3, type='side',    mission='means-of-production', reward='imperialIndustryReward', summary='Plays the Means of Production side mission (Corellia); rewards Imperial Industry.'},
    }},
    {id='imperialSecurityBureau', name='Imperial Security Bureau', cards={
      {id='isbEnforcers',    name='ISB Enforcers',    cost=2, type='secret',  summary='Secret: a deployed Stormtrooper group can attack more than once in an activation for the mission.'},
      {id='internalAffairs', name='Internal Affairs', cost=2, type='ongoing', summary='After each mission setup, add a regular Imperial Officer Deployment card to hand.'},
      {id='imperialOperative', name='Imperial Operative', cost=1, type='secret', summary='Secret: a deployed Imperial Officer gets +1 Speed, +3 Health and starts activations Focused.'},
    }},
    {id='retaliation', name='Retaliation', cards={
      {id='weaknessRevealed',  name='Weakness Revealed',  cost=2, type='ongoing', summary='Each round, deplete to weaken one hero: -1 damage attacking and -1 block defending.'},
      {id='tacticalExplosives',name='Tactical Explosives',cost=1, type='secret',  summary='Secret: at round end, an area test of perception; failures take 3 damage and Bleed; then discard or reshuffle.'},
      {id='breakingPoint',     name='Breaking Point',     cost=3, type='side',    mission='breaking-point', reward='supplyDeficit', summary='Plays the Breaking Point side mission (Yavin 4); rewards Supply Deficit.'},
    }},
  },

  -- Not Core: the Darth Vader (Lord of the Sith) pack's agenda set, kept for when packs are added. Its mission is not drafted.
  packAgendaSets = {
    {id='lordVadersCommand', name='Lord Vader\'s Command', cards={
      {id='asYouWish',    name='As You Wish',    cost=1, type='secret', summary='Secret: at round start, add the Darth Vader (Lord of the Sith) Deployment card to hand, then discard or reshuffle.'},
      {id='aDarkPower',   name='A Dark Power',   cost=2, type='secret', summary='Secret: at an optional deployment, one group costs 5 less to deploy; then discarded.'},
      {id='darkObsession',name='Dark Obsession', cost=3, type='side',   mission='dark-obsession', timePeriod={1, 6}, rewardNote='Darth Vader (Lord of the Sith) villain', summary='Plays the Dark Obsession side mission (Darth Vader pack, not Core); rewards the Vader villain.'},
    }},
  },

  -- Side mission cards. deck: red (hero), green (ally), grey (other). timePeriod = {first, last} where printed.
  sideMissions = {
    -- Red: one per Core hero.
    {mission='brushfire',       name='Brushfire',       deck='red', hero='fenn',     reward='veteranProwess',    summary='Fenn defends Onderon from Imperial reprisals.'},
    {mission='temptation',      name='Temptation',      deck='red', hero='diala',    reward='shuYensLightsaber', summary='Diala answers the dark pull where her mentor fell on Yavin 4.'},
    {mission='high-moon',       name='High Moon',       deck='red', hero='jyn',      reward='peacemaker',        summary='Jyn hunts the former partner who sold out Rebels.'},
    {mission='indebted',        name='Indebted',        deck='red', hero='gaarkhan', reward='lifeDebt',          summary='Gaarkhan frees a captured Wookiee to honour his dead brother\'s oath.'},
    {mission='loose-cannon',    name='Loose Cannon',    deck='red', hero='mak',      reward='shadowSuit',        summary='Mak finishes the sabotage of an Imperial outpost he once failed.'},
    {mission='friends-of-old',  name='Friends of Old',  deck='red', hero='gideon',   reward='fearlessLeader',    summary='Gideon answers a call for help from his old SpecForce team.'},
    -- Green: reward an ally.
    {mission='homecoming',          name='Homecoming',          deck='green', ally='lukeSkywalker', timePeriod={3, 4}, summary='Rescue Luke on Tatooine; he joins as an ally.'},
    {mission='sorry-about-the-mess',name='Sorry About the Mess',deck='green', ally='hanSolo',       timePeriod={2, 4}, summary='Back Han Solo on a Corellian job; he joins as an ally.'},
    {mission='the-spice-job',       name='The Spice Job',       deck='green', ally='chewbacca',     timePeriod={2, 7}, summary='Run Chewbacca\'s errand on Nar Shaddaa; he joins as an ally.'},
    {mission='target-of-opportunity',name='Target of Opportunity',deck='green', ally='rebelSaboteur', summary='Help a pair of saboteurs hit an Imperial facility; a Rebel Saboteur joins as an ally.'},
    -- Grey: no hero or ally.
    {mission='vipers-den',         name='Viper\'s Den',     deck='grey', reward='rebelRecon',     summary='Meet a shady informant on Tatooine for troop movement intel.'},
    {mission='luxury-cruise',      name='Luxury Cruise',    deck='grey', reward='alliedOperations', summary='Seize an Imperial shuttle under repair at Kuat.'},
    {mission='generous-donations', name='Generous Donations', deck='grey', rewardNote='credits',   summary='Slice a Moff\'s hidden accounts on Sullust; rewards credits, not a card.'},
    {mission='a-simple-task',      name='A Simple Task',    deck='grey', reward='adrenalImplant', summary='Find a stimulant formula in an abandoned Imperial base on Dantooine.'},
  },

  open = {
    'Time period: only Dark Obsession (1-6), Homecoming (3-4), Sorry About the Mess (2-4) and The Spice Job (2-7) print a time period range; every other card read shows none.',
    'Combat Coat appears in both tiers I and II with identical text and 500 credits, as does Laminate Armor in II and III at 700 credits.',
    'Supply cards and reward cards print no credit cost; only Item cards do.',
    'Reinforced Helmet is typed Helmet on the card; filed as equipment (one Helmet per hero).',
    'Lord Vader\'s Command is a Darth Vader (Lord of the Sith) pack agenda set, not Core (Dark Obsession names that pack), so it is kept in packAgendaSets, not agendaSets.',
    'No agenda card is a pure "once" type; the closest is A Dark Power, which is secret and discarded after use.',
    'Imperial class basic cards (Show of Force, Experimental Arms, Prey Upon Doubt) show no XP cost, so cost=0.',
    'Imperial Industry exists both as an agenda set and as a reward; the reward id is imperialIndustryReward to keep ids unique.',
    'Stray file Imperial Class Decks_Subversive Tactics (5 jpgs) was ignored; the agenda-Subversive-Tactics PNGs already hold all 9 cards.',
  },
}
