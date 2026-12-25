import { inflateSync } from "node:zlib";
import { walkTopLevelGroups } from "./plugin-bytes.js";

export const SMOKE_PLUGIN = "LootMan-Smoke.esp";
export const SMOKE_IDS = {
	cell: 0x800, runner: 0x801, entry: 0x802, pencil: 0x803,
	secondPencil: 0x804, container: 0x805, containerBase: 0x806, activatorBase: 0x807, excludedList: 0x808, excludedKeyword: 0x809, scrapComponent: 0x80a, weaponRecipe: 0x80b, armorRecipe: 0x80c, geometry: 0x900, stressPencil: 0xa00,
} as const;
export const SMOKE_STRESS_ITEM_COUNT = 512;
export const SMOKE_CASES = ["loose_pickup", "container_pickup", "repeat_no_duplicate"] as const;

/** Script-free fixture clones preserve master classification keywords without changing vanilla forms. */
export const SMOKE_SPECIMENS = {
 alcohol: [0x820, 0x11ea93, "ALCH", "BeerBottleStandard01"], chem: [0x821, 0x366c5, "ALCH", "Jet"],
 food: [0x822, 0x330f2, "ALCH", "SugarBombs"], cola: [0x823, 0x4835d, "ALCH", "NukaCola"],
 stimpak: [0x824, 0x23736, "ALCH", "Stimpak"], syringer: [0x825, 0x58aea, "ALCH", "BloatflyLarva"],
 water: [0x826, 0x366c0, "ALCH", "WaterPurified"], other: [0x827, 0x23742, "ALCH", "RadAway"],
 magazine: [0x828, 0x16969f, "BOOK", "PerkMagAstoundinglyAwesomeTales01"], note: [0x829, 0x1f7b00, "BOOK", "POISC_Note03"],
 bobblehead: [0x82a, 0x178b63, "MISC", "BobbleHead_Strength"], pencil: [0x82b, 0x59af8, "MISC", "Pencil"],
 grenade: [0x82c, 0xeebed, "WEAP", "fragGrenade"], mine: [0x82d, 0x10c669, "WEAP", "CryoMine"],
 weapon: [0x82e, 0x4822, "WEAP", "10mm"], armor: [0x82f, 0x7b9c6, "ARMO", "Armor_Leather_Torso"],
 clothing: [0x830, 0xf6d83, "ARMO", "ClothesWinterHat"], ammo: [0x831, 0x1f276, "AMMO", "Ammo10mm"],
 key: [0x832, 0x64129, "KEYM", "DmndArturoKey"], mod: [0x833, 0x1a8a44, "MISC", "miscmod_mod_10mm_Scope_SightsIron"],
 tape: [0x834, 0x4d1f2, "MISC", "DuctTape01"], ingredient: [0x835, 0x1d7fc, "INGR", "CopperPipe"],
 flora: [0x836, 0x1c0e69, "FLOR", "FloraHubFlower01"], actor: [0x837, 0x475df, "NPC_", "EncRadRoach"],
 excluded: [0x838, 0x59af8, "MISC", "Pencil"], excluded_keyword: [0x839, 0x59af8, "MISC", "Pencil"],
 featured: [0x83a, 0x59af8, "MISC", "Pencil"], unscrappable: [0x83b, 0x59af8, "MISC", "Pencil"],
 scrap_weapon: [0x83c, 0x4822, "WEAP", "10mm"], scrap_armor: [0x83d, 0x7b9c6, "ARMO", "Armor_Leather_Torso"],
 nameless: [0x83e, 0x59af8, "MISC", "Pencil"], nonplayable: [0x83f, 0x59af8, "MISC", "Pencil"], protected_container: [0x840, 0x1d0fb, "CONT", "DN156_StarlightFootLocker01"],
 featured_bobblehead: [0x841, 0x178b63, "MISC", "BobbleHead_Strength"],
} as const;

interface Subrecord { signature: string; data: Buffer }
export interface PluginRecord {
	signature: string; formId: number; flags: number; data: Buffer;
}

/** Bounds-checked recursive walk, including CELL's block/child groups. */
function readPluginLayout(bytes: Buffer): { records: PluginRecord[]; groups: number } {
	walkTopLevelGroups(bytes, "plugin");
	const records: PluginRecord[] = [];
	let groups = 0;
	function walk(start: number, end: number): void {
		let offset = start;
		while (offset < end) {
			if (offset + 24 > end) throw new Error("Truncated plugin header");
			const signature = bytes.toString("latin1", offset, offset + 4);
			const size = bytes.readUInt32LE(offset + 4);
			if (signature === "GRUP") {
				if (size < 24 || offset + size > end) throw new Error("Invalid nested group size");
				groups++;
				walk(offset + 24, offset + size);
				offset += size;
			} else {
				if (offset + 24 + size > end) throw new Error("Invalid record size");
				records.push({ signature, formId: bytes.readUInt32LE(offset + 12), flags: bytes.readUInt32LE(offset + 8), data: bytes.subarray(offset + 24, offset + 24 + size) });
				offset += 24 + size;
			}
		}
	}
	walk(0, bytes.length);
	return { records, groups };
}

export function readPluginRecords(bytes: Buffer): PluginRecord[] { return readPluginLayout(bytes).records; }

export function readSubrecords(record: PluginRecord): Subrecord[] {
	let bytes = record.data;
	if (record.flags & 0x40000) {
		if (bytes.length < 4) throw new Error("Truncated compressed record");
		const size = bytes.readUInt32LE(0);
		bytes = inflateSync(bytes.subarray(4));
		if (bytes.length !== size) throw new Error("Compressed record size mismatch");
	}
	const result: Subrecord[] = [];
	let offset = 0;
	let extended: number | undefined;
	while (offset < bytes.length) {
		if (offset + 6 > bytes.length) throw new Error("Truncated subrecord header");
		const signature = bytes.toString("latin1", offset, offset + 4);
		const size = extended ?? bytes.readUInt16LE(offset + 4);
		extended = undefined;
		if (offset + 6 + size > bytes.length) throw new Error("Truncated subrecord data");
		const data = bytes.subarray(offset + 6, offset + 6 + size);
		if (signature === "XXXX") {
			if (size !== 4) throw new Error("Invalid extended subrecord size");
			extended = data.readUInt32LE(0);
		} else result.push({ signature, data });
		offset += 6 + size;
	}
	if (extended !== undefined) throw new Error("Orphaned extended subrecord");
	return result;
}

function sub(signature: string, data: Buffer): Buffer {
	if (data.length > 0xffff) throw new Error("Smoke subrecord too large");
	const h = Buffer.alloc(6); h.write(signature); h.writeUInt16LE(data.length, 4);
	return Buffer.concat([h, data]);
}
function text(value: string): Buffer { return Buffer.from(`${value}\0`, "utf8"); }
function uint(value: number): Buffer { const b = Buffer.alloc(4); b.writeUInt32LE(value); return b; }
function form(local: number): number { return 0x02000000 + local; }
function record(signature: string, id: number, subs: Buffer[], flags = 0): Buffer {
	const data = Buffer.concat(subs), h = Buffer.alloc(24);
	h.write(signature); h.writeUInt32LE(data.length, 4); h.writeUInt32LE(flags, 8);
	h.writeUInt32LE(id, 12); h.writeUInt16LE(131, 20);
	return Buffer.concat([h, data]);
}
function group(label: string | number, type: number, children: Buffer[]): Buffer {
	const data = Buffer.concat(children), h = Buffer.alloc(24);
	h.write("GRUP"); h.writeUInt32LE(data.length + 24, 4);
	if (typeof label === "string") h.write(label, 8); else h.writeUInt32LE(label, 8);
	h.writeInt32LE(type, 12); return Buffer.concat([h, data]);
}
function placement(x: number, y: number, z: number, yaw = 0): Buffer {
	const b = Buffer.alloc(24); [x, y, z, 0, 0, yaw].forEach((v, i) => b.writeFloatLE(v, i * 4)); return b;
}
function ref(id: number, edid: string, base: number, position: Buffer, flags = 0, extra: Buffer[] = []): Buffer {
	return record("REFR", form(id), [sub("EDID", text(edid)), ...extra, sub("NAME", uint(base)), sub("DATA", position)], flags);
}

function scriptVMAD(name: string): Buffer {
 const script = Buffer.from(name), bytes = Buffer.alloc(8 + script.length + 3);
 bytes.writeUInt16LE(6); bytes.writeUInt16LE(2, 2); bytes.writeUInt16LE(1, 4); bytes.writeUInt16LE(script.length, 6); script.copy(bytes, 8);
 return sub("VMAD", bytes);
}

/** Build new records only. Source master bytes remain local and are never checked in. */
export function buildSmokeFixture(master: Buffer): Buffer {
	const records = readPluginRecords(master);
	function donor(id: number, signature: string, edid: string): Subrecord[] {
		const hits = records.filter(r => r.formId === id);
		if (hits.length !== 1 || hits[0].signature !== signature) throw new Error(`Missing or wrong donor ${edid}`);
		const subs = readSubrecords(hits[0]);
		if (subs.find(s => s.signature === "EDID")?.data.toString("utf8") !== `${edid}\0`) throw new Error(`Unexpected donor EDID for ${edid}`);
		return subs;
	}
	const cell = donor(0x1f7a9, "CELL", "QASmoke");
	const container = donor(0x1d0fb, "CONT", "DN156_StarlightFootLocker01");
	for (const [id, signature, edid] of [[0x1a81f, "STAT", "BldWoodPSmFlrOnly01"], [0x36cd, "STAT", "ConcBrckBgWall01"], [0x32, "STAT", "COCMarkerHeading"], [0x3b, "STAT", "XMarker"], [0x59af8, "MISC", "Pencil"], [0xf, "MISC", "Caps001"]] as const) donor(id, signature, edid);
	function exact(subs: Subrecord[], signature: string, size?: number): Buffer {
		const hits = subs.filter(s => s.signature === signature);
		if (hits.length !== 1 || (size !== undefined && hits[0].data.length !== size)) throw new Error(`Unexpected donor ${signature}`);
		return sub(signature, hits[0].data);
	}
	if (container.some(s => ["VMAD", "COCT", "CNTO", "COED", "FTYP"].includes(s.signature))) throw new Error("Container donor must be empty and script-free");
	const extras: Array<{ signature: string; bytes: Buffer }> = [];
	for (const [name, [id, sourceId, signature, edid]] of Object.entries(SMOKE_SPECIMENS)) {
		const original = donor(sourceId, signature, edid);
		let inTemplate = false;
		const subs = original.filter(s => {
			if (s.signature === "OBTE") { inTemplate = true; return false; }
			if (inTemplate) { if (s.signature === "STOP") inTemplate = false; return false; }
			return s.signature !== "VMAD";
		}).map(s => s.signature === "EDID" ? { signature: "EDID", data: text(`LTMN_Smoke_${name}`) } : s.signature === "FULL" ? { signature: "FULL", data: text(name === "nameless" ? "" : `LootMan smoke ${name}`) } : s.signature === "DESC" ? { signature: "DESC", data: text("") } : s);
		if (!subs.some(s => s.signature === "FULL")) subs.splice(1, 0, { signature: "FULL", data: text(name === "nameless" ? "" : `LootMan smoke ${name}`) });
		// Controlled identities avoid vanilla quest/script side effects and randomized object templates.
		if (signature === "BOOK") {
			const data = subs.find(s => s.signature === "DATA");
			if (data) { data.data = Buffer.from(data.data); data.data[0] &= ~1; }
		}
		// Base-game rounds have a small weight, but the weightless capacity cases need none.
		if (name === "ammo") {
			const data = subs.find(s => s.signature === "DATA");
			if (data) { data.data = Buffer.from(data.data); data.data.writeFloatLE(0, 4); }
		}
		const keywords = subs.find(s => s.signature === "KWDA");
		const addedKeyword = name === "excluded_keyword" ? form(SMOKE_IDS.excludedKeyword) : name === "featured" ? 0x1b3fac : name === "unscrappable" ? 0x1cc46a : name === "protected_container" ? 0x54ba7 : 0;
		if (addedKeyword) {
			const newKeywords = Buffer.concat([keywords?.data ?? Buffer.alloc(0), uint(addedKeyword)]);
			const kIndex = subs.findIndex(s => s.signature === "KSIZ");
			if (kIndex >= 0) subs.splice(kIndex, 2, { signature: "KSIZ", data: uint(newKeywords.length / 4) }, { signature: "KWDA", data: newKeywords });
			else subs.splice(Math.max(1, subs.findIndex(s => s.signature === "DATA")), 0, { signature: "KSIZ", data: uint(1) }, { signature: "KWDA", data: newKeywords });
		}
		extras.push({ signature, bytes: record(signature, form(id), subs.map(s => sub(s.signature, s.data)), name === "nonplayable" ? 4 : 0) });
		if (name === "pencil") {
			const pencilData = subs.filter(s => s.signature !== "EDID").map(s => sub(s.signature, s.data));
			for (let i = 0; i < SMOKE_STRESS_ITEM_COUNT; i++) {
				const id = form(SMOKE_IDS.stressPencil + i);
				const edid = sub("EDID", text(`LTMN_SmokeStressPencil${i}`));
				extras.push({ signature: "MISC", bytes: record("MISC", id, [edid, ...pencilData]) });
			}
		}
	}
	// A script-only deterministic producer: OnActivate adds exactly one cap to its actual activator.
	const acti = donor(0x3000c, "ACTI", "loot_capsStash_tin");
	extras.push({ signature: "ACTI", bytes: record("ACTI", form(SMOKE_IDS.activatorBase), [sub("EDID", text("LTMN_SmokeActivator")), scriptVMAD("LTMN2:SmokeProducer"), exact(acti, "OBND", 12), sub("FULL", text("LootMan smoke producer")), ...acti.filter(s => ["MODL", "MODT", "PNAM", "ATTX", "FNAM"].includes(s.signature)).map(s => sub(s.signature, s.data))]) });
	extras.push({ signature: "KYWD", bytes: record("KYWD", form(SMOKE_IDS.excludedKeyword), [sub("EDID", text("LTMN_SmokeExcludedKeyword")), sub("CNAM", uint(0)), sub("TNAM", uint(0))]) });
	extras.push({ signature: "FLST", bytes: record("FLST", form(SMOKE_IDS.excludedList), [sub("EDID", text("LTMN_SmokeExcludedList")), sub("LNAM", uint(form(SMOKE_SPECIMENS.excluded[0])))]) });
	// Independent fixture recipe: four raw units, no scalar, produces two steel per item.
	extras.push({ signature: "CMPO", bytes: record("CMPO", form(SMOKE_IDS.scrapComponent), [sub("EDID", text("LTMN_SmokeSteelComponent")), sub("OBND", Buffer.alloc(12)), sub("FULL", text("Smoke steel")), sub("DATA", uint(1)), sub("MNAM", uint(0x731a4))]) });
	for (const [id, made] of [[SMOKE_IDS.weaponRecipe, SMOKE_SPECIMENS.scrap_weapon[0]], [SMOKE_IDS.armorRecipe, SMOKE_SPECIMENS.scrap_armor[0]]]) {
		const count = uint(1);
		extras.push({ signature: "COBJ", bytes: record("COBJ", form(id), [sub("EDID", text(`LTMN_SmokeRecipe${id}`)), sub("FVPA", Buffer.concat([uint(form(SMOKE_IDS.scrapComponent)), uint(4)])), sub("CNAM", uint(form(made))), sub("INTV", count)]) });
	}
	const cont = record("CONT", form(SMOKE_IDS.containerBase), [sub("EDID", text("LTMN_SmokeFootlocker")), exact(container, "OBND", 12), sub("FULL", text("LootMan smoke fixture")), exact(container, "MODL"), exact(container, "MODT"), exact(container, "DATA", 5), exact(container, "SNAM", 4), exact(container, "QNAM", 4)]);
	const cellRecord = record("CELL", form(SMOKE_IDS.cell), [sub("EDID", text("LTMN_SmokeCell")), sub("FULL", text("LootMan smoke room")), sub("DATA", Buffer.from([1, 0])), exact(cell, "XCLL", 136), exact(cell, "LTMP", 4), exact(cell, "XCLW", 4), exact(cell, "XCIM", 4)]);
	// Simple REFR VMAD: v6/object format2, one zero-property script, no fragment suffix.

	const runner = ref(SMOKE_IDS.runner, "LTMN_SmokeRunner", 0x3b, placement(0, 0, 32), 0x400, [scriptVMAD("LTMN2:SmokeRunner")]);
	const temporary = [
		ref(SMOKE_IDS.entry, "LTMN_SmokeEntry", 0x32, placement(0, 0, 32)),
		ref(SMOKE_IDS.pencil, "LTMN_SmokePencil", 0x59af8, placement(64, 0, 16), 0x800),
		ref(SMOKE_IDS.secondPencil, "LTMN_SmokeSecondPencil", 0x59af8, placement(96, 0, 16), 0x800),
		ref(SMOKE_IDS.container, "LTMN_SmokeContainer", form(SMOKE_IDS.containerBase), placement(-128, 0, 0)),
	];
	let next = SMOKE_IDS.geometry as number;
	for (const x of [-256, 0, 256]) for (const y of [-256, 0, 256]) temporary.push(ref(next++, `LTMN_SmokeFloor${next}`, 0x1a81f, placement(x, y, 0)));
	for (const v of [-256, 0, 256]) {
		for (const [x, y, yaw] of [[272, v, 0], [-272, v, Math.PI], [v, 272, Math.PI / 2], [v, -272, -Math.PI / 2]]) temporary.push(ref(next++, `LTMN_SmokeWall${next}`, 0x36cd, placement(x, y, 0, yaw)));
	}
	const children = group(form(SMOKE_IDS.cell), 6, [group(form(SMOKE_IDS.cell), 8, [runner]), group(form(SMOKE_IDS.cell), 9, temporary)]);
	const cellGroup = group("CELL", 0, [group(SMOKE_IDS.cell % 10, 2, [group(Math.floor(SMOKE_IDS.cell / 10) % 10, 3, [cellRecord, children])])]);
	// xEdit GetCountedRecordCount includes each GRUP and excludes only TES4.
	const hedr = Buffer.alloc(12); hedr.writeFloatLE(1); hedr.writeUInt32LE(3 + temporary.length + extras.length + 7 + new Set(extras.map(e => e.signature)).size - 1, 4); hedr.writeUInt32LE(SMOKE_IDS.stressPencil + SMOKE_STRESS_ITEM_COUNT, 8);
	const header = record("TES4", 0, [sub("HEDR", hedr), sub("CNAM", text("LootMan developer smoke fixture")), ...["Fallout4.esm", "LootMan.esp"].flatMap(name => [sub("MAST", text(name)), sub("DATA", Buffer.alloc(8))])]);
	const extraGroup = (sig: string, first: Buffer[] = []) => group(sig, 0, [...first, ...extras.filter(e => e.signature === sig).map(e => e.bytes)]);
	// The game resolves an item's keywords while loading the item and drops unknown ones, so keywords come first.
	const output = Buffer.concat([header, extraGroup("KYWD"), extraGroup("CONT", [cont]), ...[...new Set(extras.map(e => e.signature))].filter(sig => sig !== "CONT" && sig !== "KYWD").map(sig => extraGroup(sig)), cellGroup]);
	verifySmokeFixture(output);
	return output;
}

export function verifySmokeFixture(bytes: Buffer): void {
	const { records, groups } = readPluginLayout(bytes), byId = new Map<number, PluginRecord & { subs: Subrecord[] }>();
	if (records[0].signature !== "TES4" || records[0].flags !== 0) throw new Error("Smoke must be an ordinary nonlocalized ESP");
	const header = readSubrecords(records[0]);
	const masters = header.filter(s => s.signature === "MAST").map(s => s.data.toString("utf8"));
	if (masters.join("|") !== "Fallout4.esm\0|LootMan.esp\0") throw new Error("Wrong smoke masters");
	const hedr = header.find(s => s.signature === "HEDR")?.data;
	if (hedr?.readUInt32LE(4) !== records.length - 1 + groups) throw new Error("Wrong HEDR record count");
	for (const r of records.slice(1)) {
		if (r.formId >>> 24 !== 2 || byId.has(r.formId)) throw new Error("Smoke contains an override or duplicate ID");
		byId.set(r.formId, { ...r, subs: readSubrecords(r) });
	}
	for (const id of Object.values(SMOKE_IDS).filter(id => id !== SMOKE_IDS.geometry)) if (!byId.has(form(id))) throw new Error("Missing smoke fixture record");
	const nextLocalId = Math.max(...byId.keys()) - form(0) + 1;
	if (hedr.readUInt32LE(8) !== nextLocalId) throw new Error("Wrong HEDR next ID");
	const pencil = byId.get(form(SMOKE_SPECIMENS.pencil[0]));
	const pencilComponents = pencil?.subs.find(s => s.signature === "CVPA");
	if (!pencilComponents) throw new Error("Missing pencil components");
	for (let i = 0; i < SMOKE_STRESS_ITEM_COUNT; i++) {
		const clone = byId.get(form(SMOKE_IDS.stressPencil + i));
		if (clone?.signature !== "MISC" || clone.flags !== 0) throw new Error("Missing or invalid stress pencil");
		const subs = clone.subs;
		if (subs.some(s => ["VMAD", "OBTE"].includes(s.signature)) ||
			!subs.find(s => s.signature === "CVPA")?.data.equals(pencilComponents.data)) {
			throw new Error("Stress pencil must be script-free and preserve pencil components");
		}
	}
}
