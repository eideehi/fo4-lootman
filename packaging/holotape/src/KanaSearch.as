package {
    public final class KanaSearch {
        // Keep the same UTF-16 offsets as the displayed name for the letter grid.
        public static function fold(text:String):String {
            var result:String = "";
            for (var i:int = 0; i < text.length; i++) {
                var code:int = text.charCodeAt(i);
                if (code >= 0xFF01 && code <= 0xFF5E) code -= 0xFEE0;
                else if (code == 0x3000) code = 32;
                else if (code >= 0x3041 && code <= 0x3096) code += 0x60;
                result += String.fromCharCode(code);
            }
            return result.toLowerCase();
        }

        public static function terms(text:String):Array {
            var literal:String = fold(text);
            var result:Array = [literal];
            if (!HoloCatalog.JA || !literal) return result;
            var kana:String = transliterate(literal);
            if (kana != literal) result.push(kana);
            // Keep チ and テイ, but also find スティム with "sutimu" or "suteimu".
            var loanword:String = kana.split("テイ").join("ティ").split("チ").join("ティ")
                .split("デイ").join("ディ").split("ヂ").join("ディ");
            if (loanword != kana) result.push(loanword);
            return result;
        }

        private static const SYLLABLES:Object = {
            a:"ア", i:"イ", u:"ウ", e:"エ", o:"オ",
            ka:"カ", ki:"キ", ku:"ク", ke:"ケ", ko:"コ",
            sa:"サ", si:"シ", su:"ス", se:"セ", so:"ソ", shi:"シ",
            ta:"タ", ti:"チ", tu:"ツ", te:"テ", to:"ト", chi:"チ", tsu:"ツ",
            na:"ナ", ni:"ニ", nu:"ヌ", ne:"ネ", no:"ノ", n:"ン", "n'":"ン",
            ha:"ハ", hi:"ヒ", hu:"フ", he:"ヘ", ho:"ホ", fu:"フ",
            ma:"マ", mi:"ミ", mu:"ム", me:"メ", mo:"モ",
            ya:"ヤ", yu:"ユ", yo:"ヨ",
            ra:"ラ", ri:"リ", ru:"ル", re:"レ", ro:"ロ",
            wa:"ワ", wi:"ウィ", we:"ウェ", wo:"ヲ",
            ga:"ガ", gi:"ギ", gu:"グ", ge:"ゲ", go:"ゴ",
            za:"ザ", zi:"ジ", zu:"ズ", ze:"ゼ", zo:"ゾ", ji:"ジ",
            da:"ダ", di:"ヂ", du:"ヅ", de:"デ", "do":"ド",
            ba:"バ", bi:"ビ", bu:"ブ", be:"ベ", bo:"ボ",
            pa:"パ", pi:"ピ", pu:"プ", pe:"ペ", po:"ポ",
            fa:"ファ", fi:"フィ", fe:"フェ", fo:"フォ",
            va:"ヴァ", vi:"ヴィ", vu:"ヴ", ve:"ヴェ", vo:"ヴォ",
            sha:"シャ", shu:"シュ", sho:"ショ", she:"シェ",
            cha:"チャ", chu:"チュ", cho:"チョ", che:"チェ",
            ja:"ジャ", ju:"ジュ", jo:"ジョ", je:"ジェ",
            thi:"ティ", dhi:"ディ", twu:"トゥ", dwu:"ドゥ",
            xa:"ァ", xi:"ィ", xu:"ゥ", xe:"ェ", xo:"ォ",
            la:"ァ", li:"ィ", lu:"ゥ", le:"ェ", lo:"ォ",
            xya:"ャ", xyu:"ュ", xyo:"ョ", xwa:"ヮ",
            lya:"ャ", lyu:"ュ", lyo:"ョ", lwa:"ヮ",
            xtu:"ッ", ltu:"ッ", xtsu:"ッ", ltsu:"ッ", "-":"ー"
        };

        // Only convert generated syllables. Leave pasted kana and kanji as written.
        private static function hiragana(syllable:String):String {
            var result:String = "";
            for (var i:int = 0; i < syllable.length; i++) {
                var code:int = syllable.charCodeAt(i);
                result += String.fromCharCode(code >= 0x30A1 && code <= 0x30F6 ? code - 0x60 : code);
            }
            return result;
        }

        public static function transliterate(source:String, typing:Boolean = false):String {
            var text:String = typing ? source.toLowerCase() : source;
            var result:String = "";
            for (var i:int = 0; i < text.length; ) {
                var ch:String = text.charAt(i);
                var next:String = text.charAt(i + 1);
                // A following vowel can still turn n or ny into a different syllable.
                if (typing && ch == "n" && (!next || (next == "y" && i + 2 == text.length))) {
                    result += source.substr(i);
                    break;
                }
                if (ch == "n" && next == "n"
                        && (i + 2 == text.length || "aiueoy".indexOf(text.charAt(i + 2)) < 0)) {
                    result += typing ? "ん" : "ン";
                    i += 2;
                    continue;
                }
                // Only double a consonant before a syllable. Keep "10mm" literal.
                if (ch == next && "bcdfghjkmprstz".indexOf(ch) >= 0
                        && (SYLLABLES[text.substr(i + 1, 2)] || SYLLABLES[text.substr(i + 1, 3)]
                            || text.charAt(i + 2) == "y")) {
                    result += typing ? "っ" : "ッ";
                    i++;
                    continue;
                }
                // Combine an i-row consonant with small ya, yu or yo (kya, ryo, ...).
                var small:int = next == "y" && i + 2 < text.length ? "auo".indexOf(text.charAt(i + 2)) : -1;
                var syllable:String;
                var size:int;
                if (small >= 0 && "kgsztdnhbpmrj".indexOf(ch) >= 0) {
                    syllable = SYLLABLES[ch + "i"] + "ャュョ".charAt(small);
                    size = 3;
                } else {
                    // Prefer the longest spelling. Keep incomplete or unknown input literal.
                    size = Math.min(4, text.length - i);
                    while (size > 1 && !SYLLABLES[text.substr(i, size)]) size--;
                    syllable = SYLLABLES[text.substr(i, size)] || "";
                }
                if (syllable) result += typing ? hiragana(syllable) : syllable;
                else result += source.charAt(i);
                i += size;
            }
            return result;
        }
    }
}
