Scriptname LegendaryItemQuestScript extends Quest

;---Properties------------------------------------------------------

LeveledItem Property LGND_PossibleLegendaryItemBaseLists const auto 
{AUTOFILL
Leveled list holding all the base LL_<Item> lists to use to generate Legendary items}

ActorValue Property SpawnedLegendaryItem const auto
{AUTOFILL used as a "do once" for spawning without having to have the spawning script store a variable}

Struct LegendaryModRule

	ObjectMod LegendaryObjectMod
	{A legendary Object Mod
	Filter: "mod_Legendary"}

	Formlist AllowedKeywords
	{Formlist of keywords ANY of which present on the item means this mod may be added
	Note: if none of these keywords are present, the mod can't be added to that item}

	Formlist DisallowedKeywords
	{Formlist of keywords ANY of which present on the item means this mod may not be added
	Note: this trumps AllowedKeywords}

	bool AllowGrenades = false
	{Default: false; if true this mod is allowed on grenades }

EndStruct


Struct AmmoDatum
	Ammo AmmoType
	LeveledItem AmmoLeveledList
	int Count = 1
EndStruct

LegendaryModRule[] Property LegendaryModRules auto
{After the weapon is spawned, check these rules, then add an appropriate legendary mod}

AmmoDatum[] Property AmmoData const auto
{Used to add the correct leveled list of ammo that the spawned item uses}

Formlist Property WeaponTypeGrenadesKeywordList Auto Const Mandatory
{autofill}

ObjectMod Property TestLegendaryMod Auto Const
{Has no effect. It takes the place in an item that a legendary mod takes}
GlobalVariable Property bEnableLegendaryFallback Auto Const
Formlist Property LegendaryItemActorTypes Auto Const Mandatory
{Keywords of the actors that wear a legendary item}

;---Events---------------------------------------------------

CustomEvent LegendaryMagicEffectEvent 
;used to send messages from Contact-Target enchantment effects running on things hit by legendary weapons
;to enchantment effects running on actors equipped with those lengedary weapons
;See LegendaryMagicEffectEventSenderScript & LegendaryMagicEffectEventListenScript 
;Event enums
int Property iEventType_Starting = 1 const auto hidden 
int Property iEventType_Finishing = 2 const auto hidden
int Property iEventType_OnHit = 3 const auto hidden

Event OnInit()
    PreviouslySpawnedMods = new ObjectMod[0]
EndEvent

;------------------------------------------------------

ObjectMod[] PreviouslySpawnedMods  ;used for a "do all before repeating" behavior



;------------------------------------------------------


;ideally we'd be able register for custom events directly on ActiveMagicEffect scripts,
;but since we can't, I'm having the ActiveMagicEffect script send the event through the quest script
Function SendLegendaryMagicEffectEvent(Var[] kArgs)
	;called by LegendaryMagicEffectEventSenderScript running on Contact-Target enchantment's magic effects
	debug.trace(self + "SendLegendaryMagicEffectEvent() kArgs:" + kArgs)
	SendCustomEvent("LegendaryMagicEffectEvent", kArgs)
EndFunction

;------------------------------------------------------

ObjectReference Function GenerateLegendaryItem(ObjectReference ObjectToSpawnIn, LeveledItem LeveledListOfItemsToSpawn = None, FormList ListOfSpecificModsToChooseFrom = None, FormList ListOfSpecificModsToDisallow = None)
	debug.trace(self + "GenerateLegendaryItem() ObjectToSpawnIn:" + ObjectToSpawnIn)
	if ObjectToSpawnIn.GetValue(SpawnedLegendaryItem) > 0
		debug.trace(self + "GenerateLegendaryItem() not spawning object because ObjectToSpawnIn already spawned a legendary object. " + ObjectToSpawnIn)
		RETURN None
	endif

	ObjectToSpawnIn.SetValue(SpawnedLegendaryItem, 1)

	Actor wearer = ObjectToSpawnIn as Actor
	if wearer
		if wearer.HasKeywordInFormList(LegendaryItemActorTypes) && MakeWornItemLegendary(wearer, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
			return None
		endif
		if bEnableLegendaryFallback.GetValue() == 0
			return None
		endif
	endif

	return SpawnLegendaryItem(ObjectToSpawnIn, LeveledListOfItemsToSpawn, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
endFunction

;------------------------------------------------------

bool Function MakeWornItemLegendary(Actor wearer, FormList ListOfSpecificModsToChooseFrom, FormList ListOfSpecificModsToDisallow)
	int slotCount = 44
	int firstSlot = Utility.RandomInt(0, slotCount - 1)
	int slotsChecked = 0
	while slotsChecked < slotCount
		int slot = (firstSlot + slotsChecked) % slotCount
		Form worn = wearer.GetWornItem(slot).item
		if (worn as Weapon || worn as Armor) && wearer.GetItemCount(worn) == 1
			;a copy shows which effects fit the item and its mods, and leaves the item on its wearer
			ObjectReference copy = wearer.PlaceAtMe(worn, 1, false, true, false)
			ObjectMod[] wornMods = wearer.GetWornItemMods(slot)
			int i = 0
			while i < wornMods.length
				copy.AttachMod(wornMods[i])
				i += 1
			endwhile
			ObjectMod legendaryMod = AddLegendaryMod(copy, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
			copy.Delete()
			if legendaryMod && wearer.AttachModToInventoryItem(worn, legendaryMod)
				debug.trace(self + "MakeWornItemLegendary() added " + legendaryMod + " to " + worn + " on " + wearer)
				return true
			endif
		endif
		slotsChecked += 1
	endwhile
	debug.trace(self + "MakeWornItemLegendary() found nothing to make legendary on " + wearer)
	return false
endFunction

;------------------------------------------------------

ObjectReference Function SpawnLegendaryItem(ObjectReference ObjectToSpawnIn, LeveledItem LeveledListOfItemsToSpawn, FormList ListOfSpecificModsToChooseFrom, FormList ListOfSpecificModsToDisallow)
	LeveledItem spawnList = LeveledListOfItemsToSpawn
	if !spawnList
		spawnList = LGND_PossibleLegendaryItemBaseLists
	endif

	ObjectReference item = tryPlaceAtMe(spawnList, ObjectToSpawnIn)
	if !item
		Game.Warning(self + "SpawnLegendaryItem() tryPlaceAtMe call failed to return an item")
		return none
	endIf
	if !AddLegendaryMod(item, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
		Game.Warning(self + "SpawnLegendaryItem() could not add an effect to " + item)
		item.Delete()
		return none
	endif

	Weapon itemWeapon = item.GetBaseObject() as Weapon
	if itemWeapon && itemWeapon.GetAmmo()
		int i = AmmoData.FindStruct("AmmoType", itemWeapon.GetAmmo())
		if i >= 0
			ObjectToSpawnIn.AddItem(AmmoData[i].AmmoLeveledList, AmmoData[i].Count)
		endif
	endif

	item.Enable()
	ObjectToSpawnIn.AddItem(item)
	return item
EndFunction

;------------------------------------------------------

;None when no effect fits the item, or when the item already has one
ObjectMod Function AddLegendaryMod(ObjectReference item, FormList ListOfSpecificModsToChooseFrom, FormList ListOfSpecificModsToDisallow)
	int modCount = item.GetAllMods().length
	if !item.AttachMod(TestLegendaryMod) || item.GetAllMods().length == modCount
		return none
	endif

	ObjectMod legendaryMod = getLegendaryForItem(item, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
	if legendaryMod && item.AttachMod(legendaryMod)
		return legendaryMod
	endif
	return none
endFunction

;------------------------------------------------------

ObjectReference Function tryPlaceAtMe(Form formId, ObjectReference ObjectToSpawnIn)
	ObjectReference item = none;
	int i = 0
	While (item == None && i < 50)
		item = ObjectToSpawnIn.PlaceAtMe(formId, 1, False, True, False)
		Debug.trace(Self + "tryPlaceAtMe() Retry(" + i + ") to generate base item for legendary." + item)
		i += 1
	EndWhile
	return item;
endFunction

;------------------------------------------------------

ObjectMod function getLegendaryForItem(ObjectReference item, FormList ListOfSpecificModsToChooseFrom = None, FormList ListOfSpecificModsToDisallow = None)
	debug.trace(self + "AddLegendaryMod() item:" + item)
	ObjectMod[] AllowedMods = GetAllowedMods(item, ListOfSpecificModsToChooseFrom, ListOfSpecificModsToDisallow)
	ObjectMod[] PreferredMods = new ObjectMod[0]

	;FIND THE MODS WE HAVEN'T SPAWNED RECENTLY
	int i = 0
	while (i < AllowedMods.length)
		if  PreviouslySpawnedMods.Find(AllowedMods[i]) < 0  ;not found
			;debug.trace(self + "AddLegendaryMod() adding item to PreferredMods:" + AllowedMods[i])
			PreferredMods.add(AllowedMods[i])
		endif
		i += 1
	endwhile
	
	;if we don't have anything to pick from, reset and pick from any 
	if PreferredMods.length == 0
		debug.trace(self + "AddLegendaryMod() couldn't find any previously unspawned mods, clearing PreviouslySpawnedMods and using any allowable")
		PreviouslySpawnedMods.clear()  ;*see note below
		PreferredMods = AllowedMods
	endif
	;* NOTE:
	;We aren't guaranteed to have gotten each mod yet before we clear PreviouslySpawnedMods
	;because some non-used things might not have rules that passed during current call to GetAllowedMods
	;but it's okay that we reshuffle the deck from time to time before seeing all the cards - so to speak
	;this is effectively how the various "Do All Before Repeating" functionality in the editor works
	;*** We could make this less prone to resetting if we kept seperate arrays for weapon and armor mods


	;ROLL A DIE AND PICK A MOD
	int max = PreferredMods.Length
	if max > 0
		int dieRoll = Utility.RandomInt(0, max - 1)
		ObjectMod legendaryMod = PreferredMods[dieRoll]
		PreviouslySpawnedMods.Add(legendaryMod)
		return legendaryMod

	endif

	Game.Warning(self + "getLegendaryModForItem() could not find any appropriate Legendary Mods to add to item: " + item)
	return none
endFunction

;------------------------------------------------------

ObjectMod[] Function GetAllowedMods(ObjectReference item, FormList ListOfSpecificModsToChooseFrom = None, FormList ListOfSpecificModsToDisallow = None)
	;loop through LegendaryModRules and add appropriate mods to AlloweMods
	debug.trace(self + "GetAllowedMods() item:" + item)
	debug.trace(self + "ListOfSpecificModsToDisallow: " + ListOfSpecificModsToDisallow)
	
	ObjectMod[] AllowedMods = New ObjectMod[0]
	bool isGrenade = item.HasKeywordInFormList(WeaponTypeGrenadesKeywordList)
	
	int i = 0
	while (i < LegendaryModRules.Length)
		LegendaryModRule Rule = LegendaryModRules[i]
		ObjectMod ModToConsider = Rule.LegendaryObjectMod

		;debug.trace(self + "ModToConsider: " + ModToConsider)
		
		bool continue = !isGrenade || Rule.AllowGrenades
		continue = continue && (!ListOfSpecificModsToDisallow || (ListOfSpecificModsToDisallow.Find(ModToConsider) <= -1))
		continue = continue && (!ListOfSpecificModsToChooseFrom || (ListOfSpecificModsToChooseFrom.Find(ModToConsider) >= 0))
	
		if Rule.AllowedKeywords
			continue = continue && item.HasKeywordInFormList(Rule.AllowedKeywords)
		endif

		if Rule.DisallowedKeywords
			continue = continue && !item.HasKeywordInFormList(Rule.DisallowedKeywords)
		endif

		continue = continue && ModToConsider

		if (continue)
			;debug.trace(self + "AllowedMods adding: " + ModToConsider)
			AllowedMods.add(ModToConsider)
		else
			;debug.trace(self + "AllowedMods *NOT* adding: " + ModToConsider)
		endif

		i += 1
	endwhile

	debug.trace(self + "GetAllowedMods() returning:" + AllowedMods)

	return AllowedMods
EndFunction