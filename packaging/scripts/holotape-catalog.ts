import fs from "node:fs";
import path from "node:path";

export type Language = "en" | "ja";
export const resources = path.resolve("packaging/resources/lootman");
const mcm = path.join(resources, "common/MCM/Config/LootMan");
const papyrus = path.resolve("papyrus/Scripts/Source/User/LTMN2");
const settingTypes = ["switcher", "slider", "dropdown", "hotkey"] as const;
type SettingType = (typeof settingTypes)[number];

interface Control {
	type: string;
	id?: string;
	text: string;
	help?: string;
	valueOptions?: {
		propertyName?: string;
		sourceForm?: string;
		sourceType?: string;
		min?: number;
		max?: number;
		step?: number;
		options?: string[];
	};
	action?: { function: string };
}

interface Row {
	type: string;
	label: string;
	help: string;
	categories?: string[];
	skipped?: boolean;
	path?: string;
}

export type Item = Row & {
	name: string;
	id: number;
	min?: number;
	max?: number;
	step?: number;
	fineStep?: number;
	unit?: string;
	options?: string[];
} & ({ type: SettingType; defaultValue: number } | { type: "button"; defaultValue?: never });

export interface Group extends Row {
	entries: (Group | Item | Row)[];
}

const units: Record<string, string> = { LootingRange: "M", WorkerInvokeInterval: "s", LootingTimeBudgetMs: "ms" };

function isSettingType(type: string): type is SettingType {
	return settingTypes.some(setting => setting === type);
}

function propertyDefaults(script: string): Map<string, number> {
	const source = fs.readFileSync(path.join(papyrus, script + ".psc"), "utf8");
	const defaults = new Map<string, number>();
	for (const [, type, name, initializer] of source.matchAll(/^[ \t]*(bool|int|float)\s+property\s+(\w+)\s*=\s*(true|false|[-+]?\d+(?:\.\d+)?)\s+auto\b/gim)) {
		const literal = initializer.toLowerCase();
		const value = literal === "true" ? 1 : literal === "false" ? 0 : Number(literal);
		defaults.set(`propertyvalue${type.toLowerCase()}:${name.toLowerCase()}`, value);
	}
	return defaults;
}

// The protocol uses the MCM property order, independent of the order on screen.
// Confirmation is a local dialog. Only the four named actions use the action channel.
export function catalog(lang: Language) {
	const config: { pages: { content: Control[] }[] } = JSON.parse(fs.readFileSync(path.join(mcm, "config.json"), "utf8"));
	const controls = config.pages.flatMap(p => p.content);
	const defaults = new Map([
		["lootman.esp|f9a", propertyDefaults("Properties")],
		["lootman.esp|f9b", propertyDefaults("MCM")],
	]);
	const strings = new Map<string, string>();
	const file = path.join(resources, lang, "Interface/Translations", `LootMan_${lang}.txt`);
	for (const line of fs.readFileSync(file, "utf16le").replace(/^\uFEFF/, "").split(/\r?\n/)) {
		const [key, text] = line.split("\t");
		if (text) strings.set(key, text);
	}
	function translate(key: string) {
		const text = strings.get(key);
		if (!text) throw new Error(`Missing ${lang} translation for ${key}`);
		return text;
	}
	const t = (ja: string, en: string) => lang === "ja" ? ja : en;
	const items = new Map<string, Item>();
	for (const c of controls) {
		const type = c.type === "stepper" ? "dropdown" : c.type;
		if (c.id === "ConfirmUninstall:System" || !isSettingType(type)) continue;
		const o = c.valueOptions;
		const name = o?.propertyName ?? c.id;
		if (!name || items.has(name)) throw new Error(`Missing or duplicate holotape control: ${name}`);
		const property = `${o?.sourceType?.toLowerCase()}:${name.toLowerCase()}`;
		// Holotape bindings start unassigned in the System quest's integer array.
		const defaultValue = type === "hotkey" ? 0 : defaults.get(o?.sourceForm?.toLowerCase() ?? "")?.get(property);
		if (defaultValue === undefined || !Number.isFinite(defaultValue)) {
			throw new Error(`Missing Papyrus default for holotape setting ${name}`);
		}
		const item: Item = {
			id: items.size, name, label: translate(c.text), help: c.help ? translate(c.help) : "", type, defaultValue,
		};
		if (item.type === "slider") Object.assign(item, { min: o?.min, max: o?.max, step: o?.step, unit: units[name] ?? "" });
		if (item.type === "dropdown") item.options = o?.options?.map(translate);
		if (type === "slider") {
			const { min, max, step } = o ?? {};
			if (min === undefined || max === undefined || !step || step <= 0 ||
				defaultValue < min || defaultValue > max ||
				Math.abs(min + Math.round((defaultValue - min) / step) * step - defaultValue) > 1e-6) {
				throw new Error(`Invalid slider default for ${name}: ${defaultValue}`);
			}
			item.fineStep = o?.sourceType?.toLowerCase() === "propertyvalueint" ? Math.max(1, step / 10) : step / 10;
		}
		if (type === "dropdown" && !item.options?.[defaultValue]) {
			throw new Error(`Invalid option default for ${name}: ${defaultValue}`);
		}
		items.set(name, item);
	}
	for (const name of ["MoveItems", "ScrapItems", "Install", "Uninstall"]) {
		if (!controls.some(c => c.action?.function === name)) throw new Error(`Unknown action: ${name}`);
		items.set(name, { id: items.size, name, type: "button", label: "", help: "" });
	}

	// Short labels for the two-column display. Use the full MCM help where it fits.
	function row(name: string, label?: string, help?: string): Item {
		const item = items.get(name);
		if (!item) throw new Error(`Unknown holotape item: ${name}`);
		return { ...item, label: label ?? item.label, help: help ?? item.help };
	}
	function group(label: string, help: string, ...entries: Group["entries"]): Group {
		return { type: "group", label, help, entries };
	}
	const categories = {
		ACTI: t("アクティベーター", "Activators"), ALCH: t("薬品・食料", "Chems and food"),
		AMMO: t("弾薬", "Ammo"), ARMO: t("防具", "Apparel"), BOOK: t("本", "Books"),
		CONT: t("コンテナ", "Containers"), FLOR: t("植物", "Flora"), INGR: t("材料", "Ingredients"),
		KEYM: t("鍵", "Keys"), MISC: t("ジャンク・モジュール", "Junk and mods"),
		NPC_: t("死体", "Corpses"), WEAP: t("武器", "Weapons"),
	};
	function filterRows(source: "Object" | "Inventory") {
		const rows: Item[] = [];
		for (const [suffix, label] of Object.entries(categories)) {
			const name = `Enable${source}LootingOf${suffix}`;
			if (items.has(name)) rows.push(row(name, label));
		}
		return rows;
	}
	function rule(path: string, ja: string, en: string): Row {
		return {
			type: "rulePath", path, label: t(ja, en),
			help: path + t("　登録済みの項目を削除するか、全プラグインから追加します。ゲーム再起動後に全セーブへ反映されます。",
				"  Remove entries or add from loaded plugins. Changes apply to all saves after restarting the game."),
		};
	}
	const rules = group(t("JSON アイテム設定", "JSON item rules"),
		t("所持していないアイテムも検索できます。元のファイルは変更しません。", "Find items even if you don’t own them. Original files stay intact."),
		rule("/exclude/form", "収集から除外", "Exclude items"),
		rule("/exclude/keyword", "キーワードで除外", "Exclude by keyword"),
		rule("/notify/item", "取得通知の対象", "Notify on pickup"),
		rule("/notify/category", "取得通知のカテゴリ", "Notification categories"),
		rule("/notify/legendary-equipment", "レジェンダリー装備の通知", "Notify for legendary gear"),
		rule("/include/activator", "アクティベーターを許可", "Allow activators"),
		rule("/include/activation-block", "起動制限の例外", "Activation exceptions"),
		rule("/include/featured-item", "重要アイテムを許可", "Allow featured items"),
		rule("/include/quest-item", "クエスト品を許可", "Allow quest items"),
		rule("/include/unique-item", "ユニーク品を許可", "Allow unique items"),
		rule("/include/legendary-only-exception", "レジェンダリー限定の例外", "Legendary-only exceptions"),
		rule("/alch-type/alcohol", "分類・酒類", "Classify as alcohol"),
		rule("/alch-type/chemistry", "分類・薬品", "Classify as chems"),
		rule("/alch-type/food", "分類・食料", "Classify as food"),
		rule("/alch-type/nuka-cola", "分類・ヌカ・コーラ", "Classify as Nuka-Cola"),
		rule("/alch-type/stimpak", "分類・スティムパック", "Classify as stimpaks"),
		rule("/alch-type/syringe-ammo", "分類・シリンジャー弾", "Classify as syringer ammo"),
		rule("/alch-type/water", "分類・水", "Classify as water"),
		rule("/book-type/perk-magazine", "分類・スキル雑誌", "Classify as perk magazines"),
		rule("/misc-type/bobblehead", "分類・ボブルヘッド", "Classify as bobbleheads"),
		rule("/weap-type/grenade", "分類・グレネード", "Classify as grenades"),
		rule("/weap-type/mine", "分類・地雷", "Classify as mines"));
	const groups = [
		group(t("一般設定", "General"), t("自動収集のオン・オフ、通知、効果音、ログを設定します。", "Configure automatic looting, notifications, sounds and logging."),
			row("EnableLootMan", t("自動収集", "Automatic looting"), t("周囲のアイテムを自動で収集します。", "Automatically collect nearby items.")),
			row("DisplayPickupMessage", t("取得通知", "Pickup messages")),
			row("DisplaySystemMessage", t("システム通知", "System messages")),
			row("PlayPickupSound", t("取得音", "Pickup sound")),
			row("PlayContainerAnimation", t("コンテナのアニメーション", "Container animation")),
			row("LogLevel", t("ログレベル", "Log level"), t("ログに記録する最低レベルを設定します。すべてのセーブに反映されます。", "Set the minimum log level. This applies to all saves."))),
		group(t("アイテム収集", "Looting"), t("収集範囲、間隔、所持重量、居住地での動作と処理上限を設定します。", "Set range, timing, weight limits, settlement behavior and processing limits."),
			group(t("自動収集設定", "Collection"), t("収集の範囲や間隔、アイテムの受け取り方を設定します。", "Configure search range, interval and how loot is delivered."),
				row("LootingRange", t("自動収集範囲", "Looting range"), t("プレイヤーの周囲を検索する半径を変更します。", "Set the search radius around the player in meters.")),
				row("WorkerInvokeInterval", t("収集間隔", "Looting interval"), t("自動収集を繰り返す間隔を秒単位で設定します。", "Set the interval between automatic looting passes in seconds.")),
				row("LootIsDeliverToPlayer", t("プレイヤーに直接渡す", "Deliver to player")),
				row("EnableCarryWeightLimit", t("所持重量を制限", "Limit carry weight"), t("届け先の重量上限にスタック全体が収まる場合のみ収集します。アクティベーターは除外します。", "Take only whole stacks that fit the recipient’s weight limit. Skip activators.")),
				row("CarryWeight", t("最大所持重量", "Carry weight"), t("LootManが運べる最大重量です。", "Set LootMan’s carry weight limit.")),
				row("UnlockLockedContainer", t("施錠コンテナを解錠", "Unlock containers"))),
			group(t("居住地", "Settlements"), t("居住地とワークショップでの動作を設定します。", "Set looting and linking behavior near workshops."),
				row("EnableLootingInSettlement"), row("AutomaticallyLinkAndUnlinkToWorkshop", t("ワークショップと自動連携", "Auto-link workshops")),
				row("PauseLootingInWorkshopMode", t("建築中は収集を一時停止", "Pause while building"), t("建築中もホットキーによる手動収集は使えます。", "Pause automatic looting while building. Manual looting still works."))),
			group(t("処理上限", "Processing limits"), t("収集1回あたりの処理時間または件数を制限します。", "Limit the time or the number of objects processed per pass."),
				row("UseLootingTimeBudget"), row("LootingTimeBudgetMs", t("処理時間", "Time budget"), t("収集1回あたりの最大処理時間をミリ秒単位で設定します。", "Set the maximum time per pass in milliseconds.")),
				row("MaxLootableObjectsPerPass"), row("MaxContainersPerPass"), row("MaxActorsPerPass"),
				row("MaxActivationRefsPerPass", t("アクティベーター・植物", "Activators and flora")))),
		group(t("収集フィルター", "Loot filters"), t("配置された物とインベントリの中身を別々に指定できます。", "Choose which world objects and inventory items to collect."),
			group(t("オブジェクトフィルター", "World objects"), t("ワールドに配置された収集対象を選びます。", "Select objects placed in the world."), ...filterRows("Object")),
			group(t("インベントリフィルター", "Inventory items"), t("コンテナや死体から収集するアイテムを選びます。", "Select items to take from containers and corpses."), ...filterRows("Inventory")),
			group(t("詳細フィルター", "Advanced filters"), t("アイテムの種類ごとに収集条件を絞り込みます。", "Refine the selection within each item category."),
				group(t("装備品", "Equipment"), t("レジェンダリー装備の収集条件と例外を設定します。", "Set legendary equipment rules and exceptions."),
					row("LootingLegendaryOnly"), row("AlwaysLootingExplosives"), row("AlwaysLootingClothing")),
				group(categories.ALCH, t("薬品や飲食物の種類を選びます。", "Choose which chems, food and drinks to take."),
					...["Alcohol", "Chemistry", "Food", "NukaCola", "Stimpak", "SyringerAmmo", "Water", "Other"].map(k => row("EnableALCHItem" + k))),
				group(categories.BOOK, t("スキル雑誌とその他の本を区別します。", "Choose perk magazines and other books separately."), row("EnableBOOKItemPerkMagazine"), row("EnableBOOKItemOther")),
				group(categories.MISC, t("ボブルヘッドとその他のアイテムを区別します。", "Choose bobbleheads and other miscellaneous items separately."), row("EnableMISCItemBobblehead"), row("EnableMISCItemOther")),
				group(categories.WEAP, t("グレネード、地雷、その他の武器を選びます。", "Choose grenades, mines and other weapons separately."), row("EnableWEAPItemGrenade"), row("EnableWEAPItemMine"), row("EnableWEAPItemOther"))),
			rules),
		group(t("ユーティリティ", "Utilities"), t("アイテムの移動や解体を行います。", "Move or scrap items in an inventory."),
			group(t("アイテムの移動", "Move items"), t("移動元、移動先、アイテムの種類を指定します。", "Select a source, a destination and an item type."),
				row("MoveItemsFrom"), row("MoveItemsTo"), row("MoveItemsType"),
				row("MoveItems", t("移動を実行", "Move items"), t("確定するとアイテムを移動し、この画面に結果を表示します。", "Confirm to move the selected items. The result appears on this screen."))),
			group(t("アイテムの解体", "Scrap items"), t("解体するアイテムの保管場所と種類を指定します。", "Select the inventory and item type to scrap."),
				row("ScrapItemsFrom"), row("ScrapItemsType"), row("ScrapItems", t("解体を実行", "Scrap items"), t("選択したアイテムを素材に解体します。この操作は取り消せません。", "Scrap the selected items for materials. This cannot be undone.")))),
		group(t("ホットキー", "Hotkeys"), t("このセーブで使うキーを割り当てます。MCMの割り当てとは別に保存されます。", "Bind keys for this save. MCM bindings are separate."),
			row("ToggleEnableLootMan", t("自動収集切替", "Toggle looting")),
			row("OpenLootManInventory", t("所持品を開く", "Open inventory")),
			row("ToggleLinkToWorkshop", t("ワークショップ連携", "Toggle workshop link")),
			row("ExecuteLooting", t("今すぐ収集", "Loot now")),
			row("DumpNearbyObjectDiagnostics", t("周囲の診断ログ", "Log nearby objects"))),
		group(t("システム", "System"), t("収集履歴や動作状態を確認し、導入や削除を行います。", "View recent items, check status, install or uninstall."),
			{ type: "status", label: t("動作状態", "Status"), help: t("現在のセーブでのLootManの状態です。", "LootMan’s status in this save.") },
			{
				type: "history", label: t("最近収集したアイテム", "Recently collected items"),
				help: t("ロード後に収集した直近100種類を、新しい順に表示します。", "Browse the last 100 item types collected since loading, newest first."),
				categories: [t("すべて", "All"), categories.ALCH, categories.AMMO, categories.ARMO, categories.BOOK,
					categories.INGR, categories.KEYM, categories.MISC, categories.WEAP, t("その他", "Other")],
			},
			{
				type: "history", skipped: true, label: t("最近取得できなかったもの", "Recently skipped"),
				help: t("ロード後に取得できなかったアイテムやコンテナを直近100件まで表示します。", "Browse up to 100 items and containers skipped since loading."),
				categories: [t("すべて", "All"), t("除外対象", "Excluded"), t("ロックピック不足", "Short on pins"),
					t("施錠中", "Locked"), t("クエスト用", "Quest item"), t("重量制限", "Weight limit")],
			},
			row("Install", t("強制インストール", "Force install"), t("通常のインストール条件を待たずにLootManを開始します。", "Start LootMan without waiting for the usual install conditions.")),
			row("Uninstall", t("アンインストール", "Uninstall"), t("LootManの所持品を返却し、このセーブでの動作を終了します。元に戻せません。", "Return stored items and disable LootMan permanently in this save."))),
	];
	return { groups, items: [...items.values()] };
}
