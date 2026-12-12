import { deflateSync } from "node:zlib";
import { describe, expect, it } from "vitest";
import { buildSmokeFixture, readPluginRecords, readSubrecords, verifySmokeFixture, SMOKE_SPECIMENS } from "../../scripts/smoke-fixture.js";

// Synthetic donor records only: no Bethesda binary assets are stored in these tests.
function sub(sig: string, bytes: Buffer): Buffer {
	const h = Buffer.alloc(6); h.write(sig); h.writeUInt16LE(bytes.length, 4); return Buffer.concat([h, bytes]);
}
function txt(s: string): Buffer { return Buffer.from(`${s}\0`); }
function rec(sig: string, id: number, subs: Buffer[], compressed = false): Buffer {
	let body = Buffer.concat(subs); const h = Buffer.alloc(24); h.write(sig); h.writeUInt32LE(id, 12); h.writeUInt16LE(131, 20);
	if (compressed) { const n = Buffer.alloc(4); n.writeUInt32LE(body.length); body = Buffer.concat([n, deflateSync(body)]); h.writeUInt32LE(0x40000, 8); }
	h.writeUInt32LE(body.length, 4); return Buffer.concat([h, body]);
}
function grup(sig: string, records: Buffer[]): Buffer {
	const body = Buffer.concat(records), h = Buffer.alloc(24); h.write("GRUP"); h.writeUInt32LE(body.length + 24, 4); h.write(sig, 8); return Buffer.concat([h, body]);
}
function master(options: { wrongPencil?: boolean; dirtyContainer?: boolean; compressed?: boolean } = {}): Buffer {
	const items: Array<[string, number, string]> = [["STAT", 0x1a81f, "BldWoodPSmFlrOnly01"], ["STAT", 0x36cd, "ConcBrckBgWall01"], ["STAT", 0x32, "COCMarkerHeading"], ["STAT", 0x3b, "XMarker"], ["MISC", 0x59af8, options.wrongPencil ? "WrongDonor" : "Pencil"], ["MISC", 0xf, "Caps001"]];
	const extra = [...new Map(Object.values(SMOKE_SPECIMENS).map(([, id, signature, edid]) => [id, { id, signature, edid }])).values()].filter(row => row.id !== 0x1d0fb && !items.some(item => item[1] === row.id));
    const clones = extra.map(row => rec(row.signature, row.id, [sub("EDID", txt(row.edid)), sub("OBND", Buffer.alloc(12)), sub("FULL", Buffer.alloc(4)), sub("DATA", Buffer.alloc(12)), ...(row.id === 0x178b63 ? [
        sub("KSIZ", Buffer.from([3, 0, 0, 0])),
        sub("KWDA", Buffer.from("6c5e1300ac3f1b0047940e00", "hex")),
    ] : [])]));
    const acti = rec("ACTI", 0x3000c, [sub("EDID", txt("loot_capsStash_tin")), sub("OBND", Buffer.alloc(12)), sub("MODL", txt("synthetic-activator.nif")), sub("MODT", Buffer.alloc(12))]);
    return Buffer.concat([rec("TES4", 0, []), grup("MISC", [...clones, acti]), grup("STAT", items.map(([s, id, ed]) => {
        const subs = [sub("EDID", txt(ed))];
        if (id === 0x59af8) {
            const components = Buffer.alloc(16);
            components.writeUInt32LE(0x1faad, 0);
            components.writeUInt32LE(1, 4);
            components.writeUInt32LE(0x1fac2, 8);
            components.writeUInt32LE(1, 12);
            subs.push(sub("CVPA", components), sub("VMAD", Buffer.alloc(8)));
        }
        return rec(s, id, subs);
    })), grup("CONT", [rec("CONT", 0x1d0fb, [sub("EDID", txt("DN156_StarlightFootLocker01")), sub("OBND", Buffer.alloc(12)), sub("FULL", Buffer.from([0xfe, 0xee, 0xdd, 0xcc])), sub("MODL", txt("synthetic.nif")), sub("MODT", Buffer.alloc(12, 0x11)), sub("DATA", Buffer.alloc(5)), sub("SNAM", Buffer.alloc(4)), sub("QNAM", Buffer.alloc(4)), ...(options.dirtyContainer ? [sub("CNTO", Buffer.alloc(8))] : [])])]), grup("CELL", [rec("CELL", 0x1f7a9, [sub("EDID", txt("QASmoke")), sub("FULL", Buffer.from([0xfe, 0xee, 0xdd, 0xcc])), sub("XCLL", Buffer.alloc(136, 0x22)), sub("LTMP", Buffer.alloc(4)), sub("XCLW", Buffer.alloc(4)), sub("XCIM", Buffer.alloc(4))], options.compressed)])]);
}

// Deliberately independent decoder pins on-disk IDs, subgroup types and VMAD layout.
function inspect(bytes: Buffer): Array<{ sig: string; id: number; flags: number; path: Array<[number, number]>; subs: Map<string, Buffer> }> {
	const out: ReturnType<typeof inspect> = [];
	function walk(from: number, end: number, path: Array<[number, number]>): void {
		let o = from;
		while (o < end) {
			expect(o + 24).toBeLessThanOrEqual(end);
			const sig = bytes.toString("ascii", o, o + 4), n = bytes.readUInt32LE(o + 4);
			if (sig === "GRUP") { expect(n).toBeGreaterThanOrEqual(24); expect(o + n).toBeLessThanOrEqual(end); walk(o + 24, o + n, [...path, [bytes.readInt32LE(o + 12), bytes.readUInt32LE(o + 8)]]); o += n; }
			else {
				const stop = o + 24 + n, subs = new Map<string, Buffer>(); expect(stop).toBeLessThanOrEqual(end);
				for (let p = o + 24; p < stop;) { const s = bytes.toString("ascii", p, p + 4), size = bytes.readUInt16LE(p + 4); expect(p + 6 + size).toBeLessThanOrEqual(stop); subs.set(s, bytes.subarray(p + 6, p + 6 + size)); p += 6 + size; }
				out.push({ sig, id: bytes.readUInt32LE(o + 12), flags: bytes.readUInt32LE(o + 8), path, subs }); o = stop;
			}
		}
		expect(o).toBe(end);
	}
	walk(0, bytes.length, []); return out;
}

describe("smoke fixture", () => {
	it("authors new ordinary ESP records, nested cell groups and exact controlled sources", () => {
		const bytes = buildSmokeFixture(master()), records = inspect(bytes), byId = (id: number) => records.find(r => r.id === id)!;
		expect(records).toHaveLength(581); expect(records[0].flags).toBe(0);
		const headerData = bytes.subarray(24, 24 + bytes.readUInt32LE(4));
		expect(headerData.includes(txt("Fallout4.esm"))).toBe(true); expect(headerData.includes(txt("LootMan.esp"))).toBe(true);
		// 580 new records plus 22 GRUPs, excluding TES4 (xEdit counting semantics).
		expect(records[0].subs.get("HEDR")!.readUInt32LE(4)).toBe(602);
		expect(records[0].subs.get("HEDR")!.readUInt32LE(8)).toBe(0xc00);
		expect(new Set(records.slice(1).map(r => r.id)).size).toBe(580);
		expect(records.slice(1).every(r => r.id >>> 24 === 2)).toBe(true);
		expect(records.filter(r => r.sig === "QUST")).toHaveLength(0);
		expect(byId(0x02000800).path.slice(1)).toEqual([[2, 8], [3, 4]]);
		expect(byId(0x02000800).subs.get("FULL")!.toString()).toBe("LootMan smoke room\0");
		expect(byId(0x02000800).subs.get("DATA")).toEqual(Buffer.from([1, 0]));
		expect(byId(0x02000806).subs.get("FULL")!.toString()).toBe("LootMan smoke fixture\0");
		expect(byId(0x02000806).subs.has("CNTO")).toBe(false); expect(byId(0x02000806).subs.has("VMAD")).toBe(false);
		for (const id of [0x02000803, 0x02000804]) {
			const r = byId(id); expect(r.flags).toBe(0x800); expect(r.subs.get("NAME")!.readUInt32LE()).toBe(0x59af8); expect(r.path.at(-1)).toEqual([9, 0x02000800]);
		}
		expect(byId(0x02000805).subs.get("NAME")!.readUInt32LE()).toBe(0x02000806);
		expect(byId(0x02000802).subs.get("NAME")!.readUInt32LE()).toBe(0x32);
		const runner = byId(0x02000801), vmad = runner.subs.get("VMAD")!;
		expect(runner.flags).toBe(0x400); expect(runner.path.at(-1)).toEqual([8, 0x02000800]);
		expect(vmad.readUInt16LE()).toBe(6); expect(vmad.readUInt16LE(2)).toBe(2); expect(vmad.readUInt16LE(4)).toBe(1);
		expect(vmad.subarray(8, 8 + vmad.readUInt16LE(6)).toString()).toBe("LTMN2:SmokeRunner"); expect(vmad.subarray(-3)).toEqual(Buffer.alloc(3));
		const floors = records.filter(r => r.sig === "REFR" && r.subs.get("NAME")!.readUInt32LE() === 0x1a81f);
		expect(floors).toHaveLength(9); expect(records.filter(r => r.sig === "REFR" && r.subs.get("NAME")!.readUInt32LE() === 0x36cd)).toHaveLength(12);
		expect(floors.map(r => [r.subs.get("DATA")!.readFloatLE(), r.subs.get("DATA")!.readFloatLE(4)])).toEqual([-256, 0, 256].flatMap(x => [-256, 0, 256].map(y => [x, y])));
	});
    it("authors deterministic activation, exclusion assets and independent scrap recipes", () => {
        const records = inspect(buildSmokeFixture(master())), byId = (id: number) => records.find(record => record.id === id)!;
        const featured = byId(0x02000841);
        expect(featured.sig).toBe("MISC");
        expect(featured.subs.get("KSIZ")!.readUInt32LE()).toBe(3);
        const keywords = featured.subs.get("KWDA")!;
        expect([0, 4, 8].map(offset => keywords.readUInt32LE(offset))).toEqual([0x135e6c, 0x1b3fac, 0xe9447]);
        const producer = byId(0x02000807);
        expect(producer.sig).toBe("ACTI");
        expect(producer.subs.get("VMAD")!.includes(Buffer.from("LTMN2:SmokeProducer"))).toBe(true);
        expect(byId(0x02000808).subs.get("LNAM")!.readUInt32LE()).toBe(0x02000838);
        expect(byId(0x02000809).sig).toBe("KYWD");
        expect(byId(0x0200080a).subs.get("MNAM")!.readUInt32LE()).toBe(0x731a4);
        expect(byId(0x0200080a).subs.has("GNAM")).toBe(false);
        for (const [id, made] of [[0x0200080b, 0x0200083c], [0x0200080c, 0x0200083d]]) {
            const recipe = byId(id);
            expect(recipe.sig).toBe("COBJ");
            expect(recipe.subs.get("CNAM")!.readUInt32LE()).toBe(made);
            expect(recipe.subs.get("FVPA")).toEqual(Buffer.from([10,8,0,2,4,0,0,0]));
            expect(recipe.subs.get("INTV")!.readUInt32LE()).toBe(1);
        }
        for (const [id] of Object.values(SMOKE_SPECIMENS)) {
            const specimen = byId(0x02000000 + id);
            expect(specimen.subs.has("VMAD")).toBe(false);
            expect(specimen.subs.has("OBTE")).toBe(false);
            if (id === 0x83e) expect(specimen.subs.get("FULL")).toEqual(Buffer.from([0]));
            else expect(specimen.subs.get("FULL")!.toString()).toMatch(/^LootMan smoke /);
        }
    });
	it("authors 512 distinct script-free pencils with the same CVPA as the ordinary specimen", () => {
		const records = inspect(buildSmokeFixture(master()));
		const pencil = records.find(record => record.id === 0x0200082b)!;
		expect(pencil.subs.get("CVPA")).toEqual(Buffer.from("adfa010001000000c2fa010001000000", "hex"));
		const stress = records.filter(record => record.id >= 0x02000a00 && record.id < 0x02000c00);
		expect(stress.map(record => record.id)).toEqual(Array.from({ length: 512 }, (_, i) => 0x02000a00 + i));
		for (const [i, record] of stress.entries()) {
			expect(record.sig).toBe("MISC");
			expect(record.flags).toBe(0);
			expect(record.subs.get("EDID")).toEqual(txt(`LTMN_SmokeStressPencil${i}`));
			expect(record.subs.get("CVPA")).toEqual(pencil.subs.get("CVPA"));
			expect(record.subs.has("VMAD")).toBe(false);
			expect(record.subs.has("OBTE")).toBe(false);
		}
	});
	it("rejects an incorrect next ID or a stress pencil with changed components", () => {
		const wrongNextId = buildSmokeFixture(master());
		readSubrecords(readPluginRecords(wrongNextId)[0]).find(sub => sub.signature === "HEDR")!.data.writeUInt32LE(0x915, 8);
		expect(() => verifySmokeFixture(wrongNextId)).toThrow(/next ID/);

		const wrongComponents = buildSmokeFixture(master());
		const lastPencil = readPluginRecords(wrongComponents).find(record => record.formId === 0x02000bff)!;
		readSubrecords(lastPencil).find(sub => sub.signature === "CVPA")!.data.writeUInt32LE(2, 4);
		expect(() => verifySmokeFixture(wrongComponents)).toThrow(/preserve pencil components/);
	});
	it("regenerates identically and accepts compressed donor data", () => { expect(buildSmokeFixture(master())).toEqual(buildSmokeFixture(master({ compressed: true }))); });
	it("rejects donor identity drift before authoring", () => { expect(() => buildSmokeFixture(master({ wrongPencil: true }))).toThrow(/donor EDID/); });
	it("rejects a donor with inherited inventory", () => { expect(() => buildSmokeFixture(master({ dirtyContainer: true }))).toThrow(/empty and script-free/); });
	it("rejects truncated master/group sizes", () => { expect(() => buildSmokeFixture(master().subarray(0, -1))).toThrow(); });
	it("rejects wrong generated header counts", () => {
		const bytes = buildSmokeFixture(master()), records = readPluginRecords(bytes); records[0].data[10] ^= 1;
		expect(() => verifySmokeFixture(bytes)).toThrow(/record count/);
	});
	it("decodes extended donor subrecords and rejects orphaned extensions", () => {
		const n = Buffer.alloc(4); n.writeUInt32LE(3); const extended = Buffer.concat([sub("XXXX", n), sub("MODT", Buffer.from([1, 2, 3]))]);
		expect(readSubrecords({ signature: "STAT", formId: 0, flags: 0, data: extended })[0].data).toEqual(Buffer.from([1, 2, 3]));
		expect(() => readSubrecords({ signature: "STAT", formId: 0, flags: 0, data: sub("XXXX", n) })).toThrow(/Orphaned/);
	});
});
