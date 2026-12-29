package {
    import flash.display.InteractiveObject;
    import flash.display.Stage;
    import flash.events.Event;
    import flash.text.TextField;
    import flash.text.TextFieldType;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.getTimer;

    // Keep one editable field outside the pool of labels redrawn on every mouse move.
    public final class SearchInput extends TextField {
        private var changed:Function;
        private var inputFormat:TextFormat;
        private var owner:Stage;
        private var previousFocus:InteractiveObject;
        private var bridge:Object;
        private var pending:String = "";
        private var fallbackAt:int;
        private var draft:String = "";
        private var composing:Boolean = false;
        private var nativeEdit:Boolean = false;
        private var syncing:Boolean = false;
        private var openingKey:int = 0;

        public function SearchInput(onEdit:Function, format:TextFormat) {
            changed = onEdit;
            inputFormat = format;
            type = TextFieldType.INPUT;
            multiline = wordWrap = false;
            maxChars = RecentLoot.MAX_QUERY;
            visible = false;
            tabEnabled = false;
            focusRect = false;
            addEventListener(Event.CHANGE, onChange);
            // Some Scaleform builds omit the IMEEvent class entirely.
            addEventListener("imeComposition", onComposition);
        }

        public function begin(host:Stage, f4se:Object, value:String, entryKey:int):void {
            if (!host || owner) return;
            owner = host;
            previousFocus = host.focus;
            openingKey = entryKey == 69 || entryKey == Keyboard.SPACE ? entryKey : 0;
            visible = true;
            sync(value);
            // F4SE counts these calls globally. Hold exactly one until end().
            if (f4se && f4se.AllowTextInput) {
                f4se.AllowTextInput(true);
                bridge = f4se;
            }
            owner.focus = this;
            setSelection(length, length);
        }

        public function end():void {
            var host:Stage = owner;
            var restore:Boolean = host && host.focus == this;
            owner = null;
            pending = "";
            composing = false;
            nativeEdit = false;
            visible = false;
            if (bridge) {
                bridge.AllowTextInput(false);
                bridge = null;
            }
            if (restore) host.focus = previousFocus && previousFocus.stage == host ? previousFocus : null;
            previousFocus = null;
        }

        public function sync(value:String, caret:int = -1):void {
            draft = value;
            pending = "";
            // Scaleform can reset the editor to black 12 pt Times New Roman.
            // Keep glyph advances in sync with the visible search label.
            defaultTextFormat = inputFormat;
            if (text != value) {
                // A kana conversion rewrites the native field. Do not process
                // the replacement as a second user edit.
                syncing = true;
                text = value;
                syncing = false;
                if (caret < 0) caret = length;
            }
            if (length) setTextFormat(inputFormat);
            if (caret >= 0) {
                caret = Math.min(length, caret);
                setSelection(caret, caret);
            }
        }

        private function onComposition(event:Event):void {
            pending = "";
            composing = owner != null && "text" in event && Boolean(Object(event).text);
        }

        private function onChange(event:Event):void {
            if (!owner || syncing) return;
            pending = "";
            composing = false;
            // A built-in edit (notably Backspace) may precede the bubbling key event.
            nativeEdit = true;
            // The E/Space used to open the editor can still generate a character.
            if (openingKey && text.toLowerCase() == draft.toLowerCase() + fallback(openingKey, false)) {
                sync(draft);
                return;
            }
            if (text != draft) changed(text.replace(/[\x00-\x1f\x7f]/g, ""), selectionEndIndex);
        }

        public function release(code:int):void {
            // A native edit only suppresses the fallback for that keystroke.
            // Another key may be pressed before the next ENTER_FRAME.
            nativeEdit = false;
            if (code == openingKey) openingKey = 0;
        }

        public function get hasPendingEdit():Boolean {
            return !owner || composing || pending.length > 0 || text != draft;
        }

        // KEY_DOWN can arrive without any text event on a holotape. Let native
        // editing win, including the active layout, selection and IME result.
        public function key(code:int, charCode:uint, shift:Boolean, shortcut:Boolean, repeated:Boolean):Boolean {
            if (!owner) return false;
            if (composing) {
                if (code == Keyboard.ESCAPE || code == Keyboard.ENTER) composing = false;
                return true;
            }
            if (code == openingKey && repeated) return true;
            openingKey = 0;
            if (code == Keyboard.DELETE) {
                if (!shortcut) changed("", 0);
                return true;
            }
            var ch:String = fallback(code, shift);
            if (!ch) return false;
            if (!shortcut && !nativeEdit && (!repeated || code == Keyboard.BACKSPACE)) {
                if (charCode >= 32 && charCode != 127 && charCode <= 0xFFFF)
                    ch = String.fromCharCode(charCode);
                // The character message can trail the key by several frames.
                // An actual field edit cancels the queued fallback in onChange.
                if (!pending) fallbackAt = getTimer() + 70;
                pending += ch;
            }
            return true;
        }

        private static function fallback(code:int, shift:Boolean):String {
            if (code == Keyboard.BACKSPACE) return "\b";
            if (code == Keyboard.SPACE) return " ";
            if (code >= 65 && code <= 90) return String.fromCharCode(shift ? code : code + 32);
            if (code >= 48 && code <= 57) return (shift ? ")!@#$%^&*(" : "0123456789").charAt(code - 48);
            if (code >= 96 && code <= 111) return "0123456789*+ -./".charAt(code - 96);
            if (code >= 186 && code <= 191) return (shift ? ":+<_>?" : ";=,-./").charAt(code - 186);
            if (code >= 219 && code <= 222) return (shift ? "{|}\"" : "[\\]'").charAt(code - 219);
            return "";
        }

        public function flush(immediate:Boolean = false):void {
            nativeEdit = false;
            if (!owner || composing) return;
            if (owner.focus != this) {
                owner.focus = this;
                setSelection(length, length);
            }
            if (text != draft) {
                onChange(null);
                return;
            }
            if (!pending || (!immediate && getTimer() < fallbackAt)) return;
            var beginAt:int = selectionBeginIndex;
            var endAt:int = selectionEndIndex;
            if (beginAt < 0 || endAt < 0) beginAt = endAt = length;
            var prefix:String = draft.substring(0, beginAt);
            var suffix:String = draft.substr(endAt);
            var keys:String = pending;
            pending = "";
            for (var i:int = 0; i < keys.length; i++) {
                var ch:String = keys.charAt(i);
                // Finish the preceding syllable before Backspace or a final
                // Space, just as when the field receives individual characters.
                if (i && ((ch == "\b" && keys.charAt(i - 1) != "\b")
                        || (ch == " " && i + 1 == keys.length && !suffix))) {
                    changed(prefix + suffix, prefix.length);
                    prefix = draft.substring(0, draft.length - suffix.length);
                    suffix = draft.substr(prefix.length);
                }
                if (ch == "\b") {
                    if (i == 0 && beginAt != endAt) continue;
                    var last:int = prefix.length ? prefix.charCodeAt(prefix.length - 1) : 0;
                    prefix = prefix.slice(0, last >= 0xDC00 && last <= 0xDFFF ? -2 : -1);
                } else if (prefix.length + suffix.length < maxChars) {
                    prefix += ch;
                }
            }
            changed(prefix + suffix, prefix.length);
        }
    }
}
