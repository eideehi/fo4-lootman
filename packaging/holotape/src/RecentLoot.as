package {
    // Readings supplement the snapshot for a visit. Filtering and character
    // selection remain local and never write settings.
    public final class RecentLoot {
        public static const COLUMNS:int = 14;
        public static const MAX_QUERY:int = 64;
        public var label:String;
        public var skipped:Boolean;
        public var entries:Array = [];
        public var loading:Boolean = true;
        public var editing:Boolean = false;
        public var query:String = "";
        public var draft:String = "";
        public var kanaMode:Boolean = HoloCatalog.JA;
        public var readingsRequested:Boolean = false;
        public var canConvert:Boolean = false;
        private var readingsReceived:Boolean = false;
        public var column:int = 0;
        public var matches:int = 0;
        private var items:Array = [];
        private var catalog:Boolean;
        private var categories:Array;
        private var category:int = 0;
        private var local:Function;
        // Keep the raw spelling only for the current run. For example, after
        // typing "konn" (こん) the next "i" must still yield こんに.
        private var roman:String = "";
        private var romanStart:int = 0;
        private var romanEnd:int = 0;

        public function RecentLoot(entry:Object, translate:Function) {
            local = translate;
            label = entry.label;
            skipped = Boolean(entry.skipped);
            categories = entry.categories;
            catalog = Boolean(entry.catalog);
            message(local("Reading history…", "履歴を読み込み中…"));
        }

        public function message(text:String):void {
            entries = [{type:"message", label:text, help:""}];
        }

        public function receive(records:Array):void {
            loading = false;
            for each (var record:String in records) {
                // Two prefixes, followed by a name which may itself contain colons.
                var first:int = record.indexOf(":");
                var second:int = record.indexOf(":", first + 1);
                if (first <= 0 || second <= first + 1) continue;
                var code:int = int(record.substring(0, first));
                var detail:String = record.substring(first + 1, second);
                var name:String = record.substr(second + 1);
                var kind:int = 1;
                var title:String;
                var help:String;
                if (skipped) {
                    kind = code;
                    if (kind <= 0 || kind >= categories.length) continue;
                    var split:int = name.indexOf("\n");
                    var context:String = split < 0 ? "" : name.substr(split + 1);
                    if (split >= 0) name = name.substring(0, split);
                    title = name;
                    help = "#" + detail + (context ? "  /  " + context : "") + "  /  " + name;
                } else {
                    if (int(detail) <= 0) continue;
                    while (kind < categories.length - 1 && (1 << (kind - 1)) != code) kind++;
                    title = name + "(" + detail + ")";
                    help = title;
                }
                if (!name) continue;
                items.push({type:"loot", label:title, help:help, name:name, key:KanaSearch.fold(name), spelling:name.toLowerCase(),
                    kind:kind, value:categories[kind]});
            }
            rebuild();
        }

        public function receiveReadings(results:Array):void {
            if (!readingsRequested || readingsReceived) return;
            readingsReceived = true;
            if (!results.length || (results[0] != "1" && results[0] != "0")) return;
            canConvert = results[0] == "1";
            // The native list may have changed since the snapshot. Match the
            // complete, unmodified name, including colons, across all categories.
            var readings:Object = {};
            for (var i:int = 1; i < results.length && i <= 100; i++) {
                var record:String = results[i];
                if (!record) continue;
                var split:int = record.indexOf(":");
                if (split > 0 && split < record.length - 1)
                    readings["$" + record.substr(split + 1)] = KanaSearch.fold(record.substring(0, split));
            }
            for each (var item:Object in items) item.reading = readings["$" + item.name];
            rebuild();
        }

        public function cycle(direction:int):void {
            category = (category + direction + categories.length) % categories.length;
            rebuild();
        }

        public function edit():void {
            editing = true;
            change(query);
        }

        public function finish(apply:Boolean):void {
            if (apply) query = committedDraft;
            editing = false;
            change(query);
        }

        public function toggleKana():void {
            kanaMode = !kanaMode;
            change(committedDraft);
        }

        public function get committedDraft():String {
            if (romanEnd > 0 && draft.charAt(romanEnd - 1).toLowerCase() == "n")
                return draft.substring(0, romanEnd - 1) + "ん" + draft.substr(romanEnd);
            return draft;
        }

        // The text field and the key fallback both report the edited text and
        // caret. Convert just the insertion, even when it replaces a selection.
        public function typeText(value:String, caret:int):int {
            if (value == draft) return caret;
            if (!kanaMode && value.length <= MAX_QUERY) {
                change(value);
                return caret;
            }
            var end:int = caret;
            var oldEnd:int = end + draft.length - value.length;
            // With a stale caret, the second 't' in "kitte" can look like an
            // insertion before the first. Prefer continuing the active run.
            var added:int = value.length - draft.length;
            if (roman && added > 0 && (caret == romanEnd || caret < 0)
                    && value.substring(0, romanEnd) == draft.substring(0, romanEnd)
                    && value.substr(romanEnd + added) == draft.substr(romanEnd)) {
                oldEnd = romanEnd;
                end = romanEnd + added;
            } else if (end < 0 || end > value.length || oldEnd < 0 || draft.substr(oldEnd) != value.substr(end)) {
                // Some native events arrive before the new caret is exposed.
                end = value.length;
                oldEnd = draft.length;
                while (end && oldEnd && value.charAt(end - 1) == draft.charAt(oldEnd - 1)) {
                    end--;
                    oldEnd--;
                }
            }
            var start:int = 0;
            while (start < end && start < oldEnd && value.charAt(start) == draft.charAt(start)) start++;
            var raw:String = value.substring(start, end);
            if (start == romanEnd && start == oldEnd && roman) {
                start = romanStart;
                raw = roman + raw;
            } else if (!raw && oldEnd == romanEnd && start > romanStart) {
                // Backspacing "sh" to "s" should still allow "su" to become す.
                while (start > romanStart && "abcdefghijklmnopqrstuvwxyz".indexOf(value.charAt(start - 1).toLowerCase()) >= 0)
                    start--;
                raw = value.substring(start, end);
            }
            var previous:String = committedDraft;
            var converted:String = kanaMode ? KanaSearch.transliterate(raw, true) : raw;
            var suffix:String = previous.substr(oldEnd);
            // A pasted replacement must not truncate text after the caret.
            var inserted:String = limit(converted, MAX_QUERY - start - suffix.length);
            change(previous.substring(0, start) + inserted + suffix);
            if (kanaMode && raw && inserted == converted) {
                roman = raw;
                romanStart = start;
                romanEnd = start + converted.length;
            }
            return start + inserted.length;
        }

        private function limit(value:String, available:int):String {
            value = value.substr(0, available);
            // Truncation or a single-unit backspace can leave half of a surrogate pair.
            var last:int = value.length ? value.charCodeAt(value.length - 1) : 0;
            return last >= 0xD800 && last <= 0xDBFF ? value.slice(0, -1) : value;
        }

        public function change(value:String):void {
            roman = "";
            romanStart = romanEnd = 0;
            draft = limit(value, MAX_QUERY);
            column = 0;
            rebuild();
        }

        private function collectLetters(item:Object, term:String, letters:Array, seen:Object):void {
            // Every occurrence matters, e.g. both 'n' and 'l' can follow 'a' in "canal".
            // Do not advance via indexOf("", start) in Scaleform. A blank
            // search must visit each character exactly once.
            var key:String = item.key;
            var spelling:String = item.spelling;
            for (var end:int = term.length; end < key.length; end++) {
                if (term.length && key.substr(end - term.length, term.length) != term) continue;
                var code:int = spelling.charCodeAt(end);
                if (code >= 0xDC00 && code <= 0xDFFF) continue;
                var ch:String = spelling.substr(end, code >= 0xD800 && code <= 0xDBFF ? 2 : 1);
                if (!seen[ch] && draft.length + ch.length <= MAX_QUERY) {
                    letters.push(ch);
                    seen[ch] = true;
                }
            }
        }

        private function rebuild():void {
            matches = 0;
            var terms:Array = KanaSearch.terms(editing ? draft : query);
            var letters:Array = [];
            var seen:Object = {};
            var tip:String = kanaMode
                ? local("Turn off the IME and type enpitsu for えんぴつ. Pick kanji from the grid.",
                    canConvert ? "IMEをオフにして半角英字で入力。Space で漢字に変換、もう一度でかなに戻します。"
                        : "IMEをオフにして半角英字で入力（enpitsu → えんぴつ）。漢字は一覧から選べます。")
                : local("Type a name or select letters from the grid.",
                    "英数字をそのまま入力します。ローマ字でもかなを検索できます。");
            if (catalog) {
                // Search runs over the full native catalog on submit. The current
                // result page cannot supply all possible next characters.
                if (!editing) return;
                letters = "abcdefghijklmnopqrstuvwxyz0123456789 ._-|".split("");
                if (kanaMode) letters = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをんがぎぐげござじずぜぞだぢづでどばびぶべぼぱぴぷぺぽぁぃぅぇぉゃゅょっー".split("").concat(letters);
                tip = local("Enter part of a name, plugin or ID. Submit to search all pages.",
                    "名前・プラグイン・IDの一部を入力し、確定すると全ページを検索します。");
            }
            if (editing) {
                var modes:Array = [local("Kana", "かな"), local("ABC", "英数")];
                entries = [
                    {type:"inputMode", label:local("Input mode", "入力モード"),
                        options:modes, value:modes[kanaMode ? 0 : 1], help:tip},
                    {type:"erase", label:local("Delete last character", "一文字削除"), help:tip},
                    {type:"clearSearch", label:local("Clear search", "検索語をクリア"), help:tip}
                ];
            } else {
                entries = [
                    {type:"category", label:skipped ? local("Reason", "理由") : local("Category", "カテゴリ"), value:categories[category],
                        options:categories, help:skipped
                            ? local("Filter by reason. The source ID appears below. Items may have been collected since.",
                                "理由で絞り込みます。各行の下に取得元のIDを表示します。後から取得したものも残ります。")
                            : local("Filter the last 100 item types collected since loading.",
                            "ロード後に収集した直近100種類をカテゴリで絞り込みます。")},
                    {type:"search", label:local("Search by name", "名前で検索"),
                        value:query || local("Search", "検索"), help:query || tip}
                ];
            }
            for each (var item:Object in items) {
                if (category && item.kind != category) continue;
                var matched:Boolean = false;
                for each (var term:String in terms) {
                    if (term.length && item.key.indexOf(term) < 0) {
                        // Reading offsets do not correspond to display-name
                        // characters. Only literal matches can extend the grid.
                        if (item.reading && item.reading.indexOf(term) >= 0) matched = true;
                        continue;
                    }
                    matched = true;
                    if (!editing || draft.length >= MAX_QUERY) break;
                    collectLetters(item, term, letters, seen);
                }
                if (matched) {
                    matches++;
                    if (!editing) entries.push(item);
                }
            }
            if (editing) {
                if (!catalog) letters.sort();
                for (var i:int = 0; i < letters.length; i += COLUMNS) {
                    entries.push({type:"letters", letters:letters.slice(i, i + COLUMNS), help:tip});
                }
            } else if (matches == 0) {
                entries.push({type:"message", label:items.length ? local("No matches", "一致するアイテムがありません")
                    : skipped ? local("Nothing skipped yet", "まだ未取得の記録はありません")
                    : local("No items collected yet", "まだ収集したアイテムはありません"), help:""});
            }
        }
    }
}
