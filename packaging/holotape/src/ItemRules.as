package {
    // A visit owns a single path. Native handles refer to the complete catalog,
    // never the scroll position, filtered result index or displayed name.
    public final class ItemRules {
        public var label:String;
        public var path:String;
        public var entries:Array;
        public var adding:Boolean = false;
        public var query:String = "";
        public var page:int = 0;
        public var pages:int = 0;
        public var request:int = 0;
        public var pending:int = -1;
        public var authorized:Boolean = false;
        public var status:String = "";
        public var focus:int = 0;
        private var local:Function;

        public function ItemRules(entry:Object, translate:Function) {
            label = entry.label;
            path = entry.path;
            local = translate;
        }

        public function begin(serial:int, index:int):void {
            request = serial;
            pending = index;
            authorized = false;
            status = "";
            entries = [{type:"message", label:index >= 0 ? local("Saving…", "保存中…")
                : local("Loading…", "読み込み中…")}];
        }

        public function fail(text:String):void {
            request = 0;
            entries = [{type:"message", label:text}];
            focus = 0;
        }

        public function receive(outcome:int, rows:Array):Boolean {
            request = 0;
            if (!rows.length) {
                fail(local("Cannot read rules. Check rules.json.", "設定を読めません。rules.json を確認してください。"));
                return true;
            }
            var header:Array = String(rows.shift()).split(":");
            pages = int(header[1]);
            if (page >= pages && page > 0) {
                page = Math.max(0, pages - 1);
                return false;
            }
            status = outcome < 0 ? local("Save failed", "保存に失敗しました")
                : outcome > 0 ? local("Saved · Restart game", "保存済み・ゲーム再起動で反映")
                : header[0] + local(" matches", " 件");
            var modes:Array = [local("Listed", "登録済み"), local("Available", "追加候補")];
            var action:String = adding ? local("Add", "追加") : local("Remove", "削除");
            entries = [
                {type:"ruleMode", label:local("List", "表示対象"), value:modes[int(adding)], options:modes,
                    help:local("Switch between listed entries and available records. Restart the game to apply changes to all saves.",
                        "左右で登録済みと追加候補を切り替えます。変更はゲーム再起動後に全セーブへ反映されます。")},
                {type:"search", label:local("Search by name or ID", "名前・IDで検索"),
                    value:query || local("Search", "検索"), help:query || local("Search the entire list by name, plugin or local ID.",
                        "名前、プラグイン名、ローカルIDの一部で全ページを検索します。")}
            ];
            if (pages > 1) {
                var position:String = (page + 1) + " / " + pages;
                entries.push({type:"rulePage", label:local("Page", "ページ"), value:position, options:[position], help:path});
            }
            for each (var row:String in rows) {
                var fields:Array = row.split("\n");
                if (fields.length < 3) continue;
                var name:String = fields[1] == "true" ? local("Legendary gear", "レジェンダリー装備") : fields[2];
                entries.push({type:"ruleItem", index:int(fields[0]), label:name, value:action,
                    help:fields[1] + "   " + name, source:fields[1]});
            }
            if (!rows.length) entries.push({type:"message", label:query ? local("No matches", "一致する項目がありません")
                : adding ? local("No more entries", "追加候補はありません")
                : local("Empty. Switch to Available to add items.", "登録なし。表示対象を「追加候補」に切り替えてください。")});
            if (focus == 2 && pages <= 1) focus = 0;
            return true;
        }
    }
}
