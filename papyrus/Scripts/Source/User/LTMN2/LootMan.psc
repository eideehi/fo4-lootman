Scriptname LTMN2:LootMan native hidden

; Return the game workshop id nearest ref.
int Function FindNearestValidWorkshopId(ObjectReference ref) global native

; Write a structured Papyrus event to the native LootMan log.
Function LogEvent(string component, string eventName, string fields = "", int logLevel = 2) global native

; Queue a localized LootMan system HUD notification in native code.
Function ShowSystemMessage(int messageId) global native

; Queue a localized LootMan system HUD notification with a display name token.
Function ShowSystemMessageWithName(int messageId, Form nameSource) global native

; Queue a localized config-change HUD notification ("[LootMan] <label>: <value>").
; labelKey/valueKey reuse existing $PAGE_* / value-label translation keys. Visible
; while a config terminal is open (uses the native HUD path, not Debug.Notification).
Function ShowConfigBool(string labelKey, bool value) global native
Function ShowConfigInt(string labelKey, int value) global native
Function ShowConfigFloat(string labelKey, float value) global native
Function ShowConfigText(string labelKey, string valueKey) global native

; Get the native LootMan log level. Values match trace=0 through off=6.
int Function GetLogLevel() global native

; Set the native LootMan log level. Values match trace=0 through off=6.
Function SetLogLevel(int logLevel) global native

; Format a form id as uppercase hex, or None for missing forms.
string Function GetHexID(Form form) global native

; Write a one-shot nearby object diagnostic scan to the native LootMan log.
int Function DumpNearbyObjectDiagnostics(ObjectReference player, string context = "") global native

; Register a runtime supply-link mapping for the native workshop hook.
Function RememberWorkshopSupplyLink(Form targetLocation, ObjectReference lootManWorkshop, string prefix) global native

; Remove a runtime supply-link mapping from the native workshop hook.
Function ForgetWorkshopSupplyLink(Form targetLocation, string prefix) global native

; Clear native workshop runtime state after uninstall or save preload.
Function ResetWorkshopRuntimeState(string context = "") global native

; Transfer lootable items of the specified item type from one inventory to another.
int Function TransferLootableInventoryItems(ObjectReference src, ObjectReference dest, int itemType) global native

; Transfer inventory items of the specified item type from one inventory to another.
; Items whose base form is a direct member of excludedForms stay in src.
int Function TransferInventoryItems(ObjectReference src, ObjectReference dest, int itemType, int subType, Keyword looseModKeyword, bool suppressPlayerMessages, FormList excludedForms) global native

; Return whether current runtime state allows looting.
bool Function IsLootingSafe() global native

; Move inventory items for MCM utility actions.
Function MoveInventoryItem(ObjectReference src, ObjectReference dest, Form item, int count = -1, bool silent = true) global native
Function MoveInventoryItems(ObjectReference src, ObjectReference dest, int itemType, int subType = -1, bool silent = true) global native

; Loot nearby references of the specified form type in native code.
int Function LootNearbyReferences(ObjectReference player, ObjectReference dest, ObjectReference activator, ObjectReference workshop, int formType, int itemType, bool playPickupSound, bool playContainerAnimation, bool unlockLockedContainer, Form bobbyPin, Perk locksmith01, Perk locksmith02, Perk locksmith03, Perk locksmith04) global native

; Loot all enabled nearby references in one native pass.
; Result layout: [processed, successful, moved stacks, hit object limit, hit time budget, candidates, ACTI, ALCH, AMMO, ARMO, BOOK, CONT, FLOR, INGR, KEYM, MISC, NPC_, WEAP].
int[] Function LootNearbyEnabledReferences(ObjectReference player, ObjectReference dest, ObjectReference activator, ObjectReference workshop, int enabledFormTypeMask, int itemType, bool playPickupSound, bool playContainerAnimation, bool unlockLockedContainer, Form bobbyPin, Perk locksmith01, Perk locksmith02, Perk locksmith03, Perk locksmith04) global native

; The page header is count:pages. Row handles index the immutable native catalog.
string[] Function GetItemRulePage(string path, bool adding, string query, int page) global native
bool Function SetItemRule(string path, int entryIndex, bool adding) global native

; Return up to 100 distinct recently collected items, newest first, as category:count:name.
; Category is an ITEM_TYPE bit from LTMN2:Properties, or 256 for other items.
string[] Function GetRecentLootItems() global native

; reason:sourceRefID:name followed by optional source details on a second line
string[] Function GetRecentSkippedItems() global native

; Empty input requests readings for recent items. A positive job ID can be polled.
int Function StartJapaneseSearch(string kana, bool skipped = false) global native

; Empty while pending. An empty first string indicates an unavailable result.
string[] Function PollJapaneseSearch(int job) global native

; Scrap matching inventory items into componentReceiver.
Function ScrapInventoryItems(ObjectReference inventoryOwner, ObjectReference componentReceiver, int itemType) global native
int[] Function ScrapInventoryItemsWithResults(ObjectReference inventoryOwner, ObjectReference componentReceiver, int itemType) global native

; Refresh native cached properties after Papyrus settings change.
Function OnUpdateLootManProperty(string propertyName) global native

; Play native pickup sound effects for obj.
Function PlayPickUpSound(ObjectReference player, ObjectReference obj) global native

; Run native cleanup after a successful world pickup.
Function FinalizeWorldPickup(ObjectReference ref) global native

; Print the plugin, translation, workshop hook and injection data state to the console and the native log.
Function CheckEnv() global native

; Print the lifecycle flags and the carry weight inputs of a loot pass to the console and the native log.
Function CheckStatus(ObjectReference player, ObjectReference lootManRef, ObjectReference workshop, bool isOverweight) global native
