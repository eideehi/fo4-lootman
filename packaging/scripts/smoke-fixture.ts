import { inflateSync } from "node:zlib";
import { walkTopLevelGroups } from "./plugin-bytes.js";

export const SMOKE_PLUGIN = "LootMan-Smoke.esp";
export const SMOKE_IDS = {
	cell: 0x800, runner: 0x801, entry: 0x802, pencil: 0x803,
	secondPencil: 0x804, container: 0x805, containerBase: 0x806, geometry: 0x900,
} as const;
export const SMOKE_CASES = ["loose_pickup", "container_pickup", "repeat_no_duplicate"] as const;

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
	const cont = record("CONT", form(SMOKE_IDS.containerBase), [sub("EDID", text("LTMN_SmokeFootlocker")), exact(container, "OBND", 12), sub("FULL", text("LootMan smoke fixture")), exact(container, "MODL"), exact(container, "MODT"), exact(container, "DATA", 5), exact(container, "SNAM", 4), exact(container, "QNAM", 4)]);
	const cellRecord = record("CELL", form(SMOKE_IDS.cell), [sub("EDID", text("LTMN_SmokeCell")), sub("FULL", text("LootMan smoke room")), sub("DATA", Buffer.from([1, 0])), exact(cell, "XCLL", 136), exact(cell, "LTMP", 4), exact(cell, "XCLW", 4), exact(cell, "XCIM", 4)]);
	// Simple REFR VMAD: v6/object format2, one zero-property script, no fragment suffix.
	const script = Buffer.from("LTMN2:SmokeRunner"), vmad = Buffer.alloc(8 + script.length + 3);
	vmad.writeUInt16LE(6); vmad.writeUInt16LE(2, 2); vmad.writeUInt16LE(1, 4); vmad.writeUInt16LE(script.length, 6); script.copy(vmad, 8);
	const runner = ref(SMOKE_IDS.runner, "LTMN_SmokeRunner", 0x3b, placement(0, 0, 32), 0x400, [sub("VMAD", vmad)]);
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
	const hedr = Buffer.alloc(12); hedr.writeFloatLE(1); hedr.writeUInt32LE(3 + temporary.length + 7, 4); hedr.writeUInt32LE(next, 8);
	const header = record("TES4", 0, [sub("HEDR", hedr), sub("CNAM", text("LootMan developer smoke fixture")), ...["Fallout4.esm", "LootMan.esp"].flatMap(name => [sub("MAST", text(name)), sub("DATA", Buffer.alloc(8))])]);
	const output = Buffer.concat([header, group("CONT", 0, [cont]), cellGroup]);
	verifySmokeFixture(output);
	return output;
}

export function verifySmokeFixture(bytes: Buffer): void {
	const { records, groups } = readPluginLayout(bytes), ids = new Set<number>();
	if (records[0].signature !== "TES4" || records[0].flags !== 0) throw new Error("Smoke must be an ordinary nonlocalized ESP");
	const header = readSubrecords(records[0]);
	const masters = header.filter(s => s.signature === "MAST").map(s => s.data.toString("utf8"));
	if (masters.join("|") !== "Fallout4.esm\0|LootMan.esp\0") throw new Error("Wrong smoke masters");
	if (header.find(s => s.signature === "HEDR")?.data.readUInt32LE(4) !== records.length - 1 + groups) throw new Error("Wrong HEDR record count");
	for (const r of records.slice(1)) {
		if (r.formId >>> 24 !== 2 || ids.has(r.formId)) throw new Error("Smoke contains an override or duplicate ID");
		ids.add(r.formId); readSubrecords(r);
	}
	for (const id of Object.values(SMOKE_IDS).filter(id => id !== SMOKE_IDS.geometry)) if (!ids.has(form(id))) throw new Error("Missing smoke fixture record");
}
