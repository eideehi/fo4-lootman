package {
    import flash.display.DisplayObject;
    import flash.display.DisplayObjectContainer;
    import flash.display.MovieClip;
    import flash.display.Shape;
    import flash.events.Event;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.geom.Point;
    import flash.text.TextField;
    import flash.text.TextFieldType;
    import flash.text.TextFormat;

    public dynamic class HolotapeSmoke extends MovieClip {
        private static const ROW_TOP:int = 142;
        private static const ROW_STEP:int = 56;
        private static const ROW_COUNT:int = 6;
        private static const LABEL_X:int = 87;
        private static const VALUE_TEXT_X:int = 544;
        private static const DROPDOWN_TEXT_X:int = 556;
        private static const BINDING_TEXT_X:int = 312;
        private static const PREVIOUS_TEXT_X:int = 80;
        private static const FOOTER_TEXT_Y:int = 581;
        private static const FOCUSED_FOOTER_COLOR:uint = 0x080F0D;

        private var playbackArmed:Boolean = false;

        public function HolotapeSmoke() {
            mouseEnabled = false;
            mouseChildren = false;
        }

        public function inspectTape():String {
            playbackArmed = false;
            try {
                var tape:Object = findTape();
                if (tape.reason != null) return tape.reason;
                if (!isSelected(tape)) tape.list.selectedIndex = tape.index;
                if (!isSelected(tape)) return "SELECTION_PENDING";
                playbackArmed = true;
                return "SELECTED";
            } catch (error:Error) {
                return "INSPECT_ERROR " + error.message;
            }
            return "INSPECT_ERROR";
        }

        public function playTape():String {
            if (!playbackArmed) return "INSPECT_REQUIRED";
            playbackArmed = false;
            try {
                var tape:Object = findTape();
                if (tape.reason != null) return tape.reason;
                if (!isSelected(tape)) return "SELECTION_CHANGED";
                var code:Object = member(tape.menu, "BGSCodeObj");
                if (!(member(code, "SelectItem") is Function)) return "SELECT_ITEM_UNAVAILABLE";
                code.SelectItem(tape.index);
                return "PLAY";
            } catch (error:Error) {
                return "PLAY_ERROR " + error.message;
            }
            return "PLAY_ERROR";
        }

        public function title():String {
            for each (var text:TextField in visibleText()) {
                if (text.x == 53 && text.y == 67) return text.text;
            }
            return "";
        }

        // Columns are row label, right-hand value/control, and hotkey binding.
        public function field(row:int, column:int):String {
            if (row < 0 || row >= ROW_COUNT) return "";
            var parts:Array = [];
            for each (var text:TextField in visibleText()) {
                if (rowAt(text.y) != row) continue;
                if ((column == 0 && text.x == LABEL_X)
                        || (column == 1 && (text.x == VALUE_TEXT_X || text.x == DROPDOWN_TEXT_X))
                        || (column == 2 && text.x == BINDING_TEXT_X)) {
                    parts.push(text.text);
                }
            }
            return parts.join(" ");
        }

        public function footer(index:int):String {
            for each (var text:TextField in visibleText()) {
                if (footerIndex(text) == index) return text.text;
            }
            return "";
        }

        // 0–5 are visible rows, 7 can also be Reset Category, and 8 is Back/Close.
        public function focused():int {
            for each (var text:TextField in visibleText()) {
                var row:int = rowAt(text.y);
                if (row >= 0 && text.x == LABEL_X && text.getTextFormat().bold === true) return row;
                if (uint(text.getTextFormat().color) == FOCUSED_FOOTER_COLOR) {
                    var footer:int = footerIndex(text);
                    if (footer >= 0) return footer;
                }
            }
            return -1;
        }

        public function screen():String {
            var parts:Array = [];
            for each (var text:TextField in visibleText()) {
                parts.push(text.text);
            }
            return parts.join(" | ");
        }

        public function historyItemCount(name:String):int {
            if (name == "") return -1;
            // ArcJet also has ordinary loot. Read beyond the first four items
            // and restore the filter controls before the next input.
            var pages:int = 0;
            var count:int = visibleCount(name);
            while (count == 0 && pages < 17) {
                var previous:String = screen();
                pressKey(34);
                if (screen() == previous) break;
                pages++;
                count = visibleCount(name);
            }
            while (pages-- > 0) pressKey(33);
            return count;
        }

        private function visibleCount(name:String):int {
            var count:int = 0;
            for (var row:int = 0; row < ROW_COUNT; row++) {
                var label:String = field(row, 0);
                if (label.indexOf(name + "(") != 0 || label.charAt(label.length - 1) != ")") continue;
                if (count != 0) return -1;
                count = int(label.substring(name.length + 1, label.length - 1));
            }
            return count;
        }

        public function chooseHistoryCharacter(name:String, excludedName:String):String {
            if (title() != "名前で検索") return "";
            name = name.toLowerCase();
            excludedName = excludedName.toLowerCase();
            for (var i:int = 0; i < name.length; i++) {
                var character:String = name.charAt(i);
                if (/\S/.test(character) && excludedName.indexOf(character) < 0 && clickText(character)) return character;
            }
            return "";
        }

        public function clickText(label:String):Boolean {
            if (label == "") return false;
            var target:TextField;
            for each (var text:TextField in visibleText()) {
                if (text.text != label) continue;
                if (target) return false;
                target = text;
            }
            if (!target) return false;
            var movie:DisplayObjectContainer = productMovie();
            if (!movie) return false;
            var center:Point = new Point(target.width / 2, target.height / 2);
            var point:Point = movie.globalToLocal(target.localToGlobal(center));
            return mouse(Math.round(point.x), Math.round(point.y), true)
                && mouse(Math.round(point.x), Math.round(point.y), false);
        }

        private function searchInput():TextField {
            var movie:DisplayObjectContainer = productMovie();
            var input:TextField = stage ? stage.focus as TextField : null;
            if (!movie || !input || input.type != TextFieldType.INPUT || !movie.contains(input)) return null;
            return input;
        }

        public function searchText():String {
            var input:TextField = searchInput();
            return input ? input.text : "NO_INPUT";
        }

        // Read the label between the title and result count independently of
        // the focused INPUT. The editor may retain text even if nothing draws.
        private function searchLabel():TextField {
            var movie:DisplayObjectContainer = productMovie();
            for each (var text:TextField in visibleText()) {
                if (text.type != TextFieldType.DYNAMIC || text.width <= 0 || text.height <= 0) continue;
                var point:Point = movie.globalToLocal(text.localToGlobal(new Point(0, text.height / 2)));
                if (point.x < 280 || point.x + text.width > 650 || point.y < 65 || point.y > 107) continue;
                return text;
            }
            return null;
        }

        public function searchShows(value:String, tail:Boolean):Boolean {
            var label:TextField = searchLabel();
            if (value == "") return !label;
            if (!label || label.textWidth <= 0 || label.textHeight <= 0) return false;
            if (!tail) return label.text == value;
            return label.text.slice(-value.length) == value && label.textWidth <= label.width;
        }

        // Compare the real INPUT, the search label and an ordinary title.
        // Only formatting and display-list metadata may enter the smoke log.
        public function searchFormat(kind:String):String {
            kind = kind.toLowerCase();
            var text:TextField;
            if (kind == "input") text = searchInput();
            else if (kind == "label") text = searchLabel();
            else {
                for each (var field:TextField in visibleText()) {
                    if (field.x == 53 && field.y == 67) {
                        text = field;
                        break;
                    }
                }
            }
            if (!text) return "missing";
            var format:TextFormat = text.getTextFormat();
            var movie:DisplayObjectContainer = productMovie();
            var order:String = "";
            for (var item:DisplayObject = text; item && item != movie; item = item.parent) {
                order = item.parent.getChildIndex(item) + "/" + order;
            }
            return "font=" + format.font + " size=" + format.size + " color=" + format.color
                + " textWidth=" + text.textWidth + " textHeight=" + text.textHeight
                + " rect=" + text.x + "," + text.y + "," + text.width + "," + text.height
                + " alpha=" + text.alpha + " visible=" + text.visible + " embedFonts=" + text.embedFonts
                + " order=" + order + " scroll=" + text.scrollH + " caret=" + text.caretIndex;
        }

        public function probeResult():String {
            var input:TextField = searchInput();
            if (!input) return "focus_lost";
            // Never log the contents of a live input field.
            return "length=" + input.length + " exact=" + (input.text == "えんぴつ")
                + " doubled=" + (input.text == "えんぴつこんにちはぽけっと");
        }

        // Synthetic textInput has no default insertion. Model the resulting
        // field change explicitly and let the product update its own draft.
        public function changeSearch(value:String):Boolean {
            var input:TextField = searchInput();
            if (!input || title() != "名前で検索") return false;
            input.text = value;
            input.setSelection(value.length, value.length);
            input.dispatchEvent(new Event(Event.CHANGE, true));
            return true;
        }

        public function noSearchMatches():Boolean {
            for each (var text:TextField in visibleText()) {
                if (text.x == 484 && text.y == 77) return /(^|\s)0\s*種類$/.test(text.text);
            }
            return false;
        }

        public function typeSearchE():Boolean {
            var input:TextField = searchInput();
            if (!input || title() != "名前で検索") return false;
            sendKey(69, true, false, false);
            var changed:Boolean = changeSearch(input.text + "e");
            sendKey(69, false, false, false);
            return changed;
        }

        public function mixedSearchKeys():Boolean {
            // A native E and a fallback-only P can arrive before the next frame.
            if (!typeSearchE()) return false;
            pressKey(80);
            return true;
        }

        public function actionTimedOut():Boolean {
            return screen().indexOf("操作から応答がありません") >= 0;
        }

        public function sendKey(code:int, down:Boolean, shift:Boolean, ctrl:Boolean):int {
            if (!stage || !productMovie()) return -1;
            var event:KeyboardEvent = new KeyboardEvent(down ? KeyboardEvent.KEY_DOWN : KeyboardEvent.KEY_UP, true);
            // Some Scaleform versions ignore the Flash constructor's optional arguments.
            event.keyCode = code;
            event.shiftKey = shift;
            event.ctrlKey = ctrl;
            var input:TextField = searchInput();
            if (input) input.dispatchEvent(event);
            else stage.dispatchEvent(event);
            return event.keyCode;
        }

        public function confirmFilterReset():String {
            if (title() != "カテゴリ初期化" || focused() != 1 || field(0, 0) != "キャンセル"
                    || field(1, 0) != "初期値に戻す" || field(2, 0) != "") return "UNSAFE_PROMPT";
            pressKey(13);
            var progress:String = "";
            for each (var text:TextField in visibleText()) {
                if (text.x == 484 && text.y == 77) progress = text.text;
            }
            var before:String = field(5, 1);
            if (title() != "インベントリフィルター" || field(5, 0) != "武器"
                    || progress.indexOf("初期化中 ") != 0 || (before != "ON" && before != "OFF")) {
                return "NO_PROGRESS " + progress;
            }

            // Both inputs reach the movie before it can receive an asynchronous acknowledgment.
            var beforeFocus:int = focused();
            pressKey(38);
            pressKey(before == "ON" ? 37 : 39);
            var after:String = field(5, 1);
            if (after == before && beforeFocus == 7 && focused() == beforeFocus && progress == "初期化中 0/2") return "BLOCKED";
            return "UNEXPECTED " + progress
                + " value=" + before + "->" + after + " focus=" + beforeFocus + "->" + focused();
        }

        public function confirmUtility(operation:String):String {
            // Papyrus can intern these names with an initial capital.
            operation = operation.toLowerCase();
            if (focused() != 1 || field(0, 0) != "キャンセル" || field(1, 0) != "実行する"
                    || field(2, 0) != "") return "UNSAFE_PROMPT";
            var scrap:Boolean = operation == "scrap" && title() == "解体を実行"
                && /解体元 LootMan\s+種類 ジャンク/.test(screen());
            var move:Boolean = operation == "move" && title() == "移動を実行"
                && /移動元 LootMan → 移動先 プレイヤー\s+種類 薬品・食料/.test(screen());
            if (!scrap && !move) return "UNSAFE_PROMPT";
            pressKey(13);
            return utilityProgress();
        }

        public function utilityProgress():String {
            var movie:DisplayObjectContainer = productMovie();
            if (!movie) return "";
            for each (var text:TextField in visibleText()) {
                if (text.x != VALUE_TEXT_X || text.y != 512) continue;
                if (text.text != "実行中" && text.text != "完了") continue;
                var filled:int = utilitySegments(movie, 517, 18);
                var empty:int = utilitySegments(movie, 524, 4);
                if (filled + empty == 5 && (text.text == "完了" ? filled == 5 : filled > 0 && empty > 0)) {
                    return text.text;
                }
                return text.text + " invalid_bar filled=" + filled + " empty=" + empty;
            }
            return "";
        }

        private function utilitySegments(item:DisplayObject, y:int, height:int):int {
            if (!item.visible || item == this) return 0;
            if (item is Shape) {
                var slot:Number = (item.x - 80) / 85;
                return slot >= 0 && slot < 5 && slot == int(slot) && item.y == y
                    && item.width == 79 && item.height == height ? 1 : 0;
            }
            var container:DisplayObjectContainer = item as DisplayObjectContainer;
            if (!container) return 0;
            var count:int = 0;
            for (var index:int = 0; index < container.numChildren; index++) {
                count += utilitySegments(container.getChildAt(index), y, height);
            }
            return count;
        }

        private function pressKey(code:int):void {
            sendKey(code, true, false, false);
            sendKey(code, false, false, false);
        }

        public function mouse(x:int, y:int, down:Boolean):Boolean {
            return dispatchMouse(x, y, down ? MouseEvent.MOUSE_DOWN : MouseEvent.MOUSE_UP, down, 0);
        }

        public function wheel(x:int, y:int, delta:int):Boolean {
            return delta != 0 && dispatchMouse(x, y, MouseEvent.MOUSE_WHEEL, false, delta);
        }

        private function dispatchMouse(x:int, y:int, type:String, down:Boolean, delta:int):Boolean {
            var movie:DisplayObjectContainer = productMovie();
            if (!movie || !movie.parent || !stage) return false;

            // Mouse handlers read the movie's mouseX/mouseY. Align the requested
            // point with the current pointer for this synchronous event only.
            var owner:DisplayObjectContainer = movie.parent;
            var mousePosition:Point = new Point(owner.mouseX, owner.mouseY);
            var target:Point = owner.globalToLocal(movie.localToGlobal(new Point(x, y)));
            if (!isFinite(mousePosition.x - target.x) || !isFinite(mousePosition.y - target.y)) return false;
            var oldX:Number = movie.x;
            var oldY:Number = movie.y;
            try {
                movie.x = oldX + mousePosition.x - target.x;
                movie.y = oldY + mousePosition.y - target.y;
                if (!(Math.abs(movie.mouseX - x) <= 1 && Math.abs(movie.mouseY - y) <= 1)) return false;
                var event:MouseEvent = new MouseEvent(type, true, false, stage.mouseX, stage.mouseY,
                    null, false, false, false, down, delta);
                if (delta != 0) {
                    event.delta = delta;
                    if (event.delta != delta) return false;
                }
                stage.dispatchEvent(event);
            } finally {
                movie.x = oldX;
                movie.y = oldY;
            }
            return true;
        }

        private function productMovie():DisplayObjectContainer {
            for (var owner:DisplayObjectContainer = parent; owner != null; owner = owner.parent) {
                if ("ltSession" in owner && "ltSessionButton" in owner) return owner;
            }
            return null;
        }

        private function visibleText():Vector.<TextField> {
            var result:Vector.<TextField> = new Vector.<TextField>();
            var movie:DisplayObjectContainer = productMovie();
            if (movie) collectText(movie, result);
            return result;
        }

        private function collectText(item:DisplayObject, result:Vector.<TextField>):void {
            if (!item.visible || item.alpha <= 0 || item == this) return;
            var text:TextField = item as TextField;
            if (text && text.text.length != 0) result.push(text);
            var container:DisplayObjectContainer = item as DisplayObjectContainer;
            if (!container) return;
            for (var index:int = 0; index < container.numChildren; index++) {
                collectText(container.getChildAt(index), result);
            }
        }

        private function rowAt(y:Number):int {
            var row:int = Math.floor((y - ROW_TOP) / ROW_STEP);
            return row >= 0 && row < ROW_COUNT ? row : -1;
        }

        private function footerIndex(text:TextField):int {
            if (text.y != FOOTER_TEXT_Y) return -1;
            if (text.x == PREVIOUS_TEXT_X) return 6;
            if (text.x == BINDING_TEXT_X) return 7;
            if (text.x == VALUE_TEXT_X) return 8;
            return -1;
        }

        private function findTape():Object {
            var menu:Object;
            for (var owner:DisplayObjectContainer = parent; owner != null; owner = owner.parent) {
                menu = member(owner, "Menu_mc");
                if (menu != null) break;
            }
            if (menu == null) return {reason: "MENU_NOT_READY"};
            var items:Array = member(member(menu, "DataObj"), "InvItems") as Array;
            if (items == null || items.length == 0) return {reason: "INVENTORY_NOT_READY"};
            var list:Object = member(member(menu, "CurrentPage"), "List_mc");
            if (list == null || !("selectedIndex" in list) || !("selectedEntry" in list)) {
                return {reason: "INVENTORY_LIST_NOT_READY"};
            }

            var index:int = -1;
            var title:String;
            for (var i:int = 0; i < items.length; i++) {
                var label:String = member(items[i], "text") as String;
                if (label == "LootMan 設定" || label == "LootMan Configuration") {
                    if (index >= 0) return {reason: "TAPE_AMBIGUOUS"};
                    index = i;
                    title = label;
                }
            }
            if (index < 0) return {reason: "TAPE_NOT_FOUND"};
            return {menu: menu, list: list, index: index, title: title};
        }

        private function isSelected(tape:Object):Boolean {
            return tape.list.selectedIndex == tape.index
                && member(tape.list.selectedEntry, "text") === tape.title;
        }

        private function member(object:Object, name:String):Object {
            return object != null && name in object ? object[name] : null;
        }
    }
}
