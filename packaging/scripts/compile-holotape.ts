import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { checkFile, isCliEntry, requireEnv } from "./config.js";
import { catalog, type Language, resources } from "./holotape-catalog.js";
import { parseTranslationStrings } from "./translation-xml.js";

const source = path.resolve("packaging/holotape/src");
const build = path.resolve("packaging/build/holotape/common");
const movie = "LootManConfig.swf";

// The two installers supply different NOTE names. Resolve them from the same
// dictionary as the plugins so a renamed tape only needs one translation edit.
export function tapeNames(): Record<Language, string> {
	const xml = fs.readFileSync("translation/Lootman_en_ja.xml", "utf8");
	const notes = parseTranslationStrings(xml).filter(row => row.edid === "LTMN_ConfigHolotape" && row.rec === "NOTE:FULL");
	const [note] = notes;
	if (notes.length !== 1 || !note?.source || !note.dest || note.source === note.dest) {
		throw new Error("Expected distinct English and Japanese names for LTMN_ConfigHolotape");
	}
	return { en: note.source, ja: note.dest };
}

// The movie is distributed precompiled. Record exactly which inputs went into it
// so tests can detect stale assets without requiring the Flex SDK on every build.
export function movieSources() {
	const names = tapeNames();
	const variants = (["en", "ja"] as const).map(lang => ({ lang, name: names[lang], groups: catalog(lang).groups }));
	const template = `package {
	public final class HoloCatalog {
		public static const sourceHash:String = "@HASH@";
		private static const variants:Array = ${JSON.stringify(variants)};
		private static var current:Object = variants[0];

		public static function select(tapeName:String):void {
			current = variants[0];
			for each (var variant:Object in variants) {
				// Sorting mods can add tags before or after the original title.
				if (tapeName && tapeName.indexOf(variant.name) >= 0) {
					current = variant;
					break;
				}
			}
		}

		public static function get JA():Boolean { return current.lang == "ja"; }
		public static function get groups():Array { return current.groups; }
	}
}
`;
	const files = fs.readdirSync(source).filter(name => name.endsWith(".as")).sort();
	const hash = createHash("sha256").update(template);
	for (const file of files) {
		hash.update(file).update(fs.readFileSync(path.join(source, file), "utf8").replaceAll("\r\n", "\n"));
	}
	const digest = hash.digest("hex");
	return { files, digest, definition: template.replace("@HASH@", digest) };
}

function compile() {
	const compiler = checkFile(path.resolve(requireEnv("FLEX_HOME"), "lib/mxmlc.jar"));
	const player = checkFile(path.resolve(requireEnv("PLAYERGLOBAL_SWC")));
	fs.mkdirSync(build, { recursive: true });
	const { files, definition } = movieSources();
	for (const file of files) fs.copyFileSync(path.join(source, file), path.join(build, file));
	fs.writeFileSync(path.join(build, "HoloCatalog.as"), definition);
	execFileSync("java", [
		"-jar", compiler, "-load-config=", "-theme=", "-compiler.fonts.local-fonts-snapshot=",
		"-compiler.library-path=", "-compiler.source-path=", "-compiler.external-library-path=" + player,
		"-target-player=10.2", "-swf-version=11", "-static-link-runtime-shared-libraries=true",
		"-default-size=876,700", "-default-frame-rate=30", "-debug=false", "-output=" + movie, "LootManConfig.as",
	], { cwd: build, stdio: "inherit" });
	const dir = path.join(resources, "common", "Programs");
	fs.mkdirSync(dir, { recursive: true });
	fs.copyFileSync(path.join(build, movie), path.join(dir, movie));
}

if (isCliEntry("compile-holotape")) compile();
