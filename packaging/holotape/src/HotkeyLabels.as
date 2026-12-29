package {
    public final class HotkeyLabels {
        private static const PAD_EN:Array = [
            "D-pad ↑", "D-pad ↓", "D-pad ←", "D-pad →", "Start", "Back", "LS", "RS",
            "LB", "RB", "A", "B", "X", "Y", "LT", "RT"
        ];
        private static const PAD_JA:Array = [
            "十字 ↑", "十字 ↓", "十字 ←", "十字 →", "Start", "Back", "LS", "RS",
            "LB", "RB", "A", "B", "X", "Y", "LT", "RT"
        ];
        private static const NAVIGATION:Array = ["Space", "PgUp", "PgDn", "End", "Home", "←", "↑", "→", "↓"];
        private static const MODIFIERS:Array = ["L Shift", "R Shift", "L Ctrl", "R Ctrl", "L Alt", "R Alt"];
        private static const PUNCTUATION:Array = [";", "=", ",", "-", ".", "/"];
        private static const BRACKETS:Array = ["[", "\\", "]", "'"];

        // Codes delivered by F4SE's BS_BUTTON_CODE key events.
        public static function valid(code:int):Boolean {
            return code == 8 || code == 9 || code == 13 || code == 19 || code == 20 || code == 27
                || (code >= 32 && code <= 40) || (code >= 44 && code <= 46)
                || (code >= 48 && code <= 57) || (code >= 65 && code <= 90) || code == 93
                || (code >= 96 && code <= 107) || (code >= 109 && code <= 123)
                || code == 144 || code == 145 || (code >= 160 && code <= 165)
                || (code >= 186 && code <= 191) || (code >= 219 && code <= 222);
        }

        public static function scan(keyCode:uint, location:uint):int {
            if (keyCode >= 16 && keyCode <= 18) return 160 + (keyCode - 16) * 2 + (location == 2 ? 1 : 0);
            return valid(keyCode) ? int(keyCode) : 0;
        }

        public static function prefix(mask:int):String {
            return ((mask & 2) ? "Ctrl+" : "") + ((mask & 4) ? "Alt+" : "") + ((mask & 1) ? "Shift+" : "");
        }

        public static function label(code:int):String {
            if (code == 0) return HoloCatalog.JA ? "割当なし" : "Unbound";
            if (code >= 266 && code <= 281) return (HoloCatalog.JA ? PAD_JA : PAD_EN)[code - 266];
            if (code >= 512) return prefix(code >> 9) + label(code & 511);
            if ((code >= 48 && code <= 57) || (code >= 65 && code <= 90)) return String.fromCharCode(code);
            if (code >= 96 && code <= 105) return "Num " + (code - 96);
            if (code >= 112 && code <= 123) return "F" + (code - 111);
            if (code >= 32 && code <= 40) return NAVIGATION[code - 32];
            if (code >= 160 && code <= 165) return MODIFIERS[code - 160];
            if (code >= 186 && code <= 191) return PUNCTUATION[code - 186];
            if (code >= 219 && code <= 222) return BRACKETS[code - 219];
            switch (code) {
                case 8: return "Backspace";
                case 9: return "Tab";
                case 13: return "Enter";
                case 19: return "Pause";
                case 20: return "CapsLock";
                case 27: return "Esc";
                case 44: return "PrtSc";
                case 45: return "Insert";
                case 46: return "Delete";
                case 93: return "Menu";
                case 106: return "Num *";
                case 107: return "Num +";
                case 109: return "Num -";
                case 110: return "Num .";
                case 111: return "Num /";
                case 144: return "NumLock";
                case 145: return "Scroll";
            }
            return HoloCatalog.JA ? "割当不可" : "Unsupported";
        }
    }
}
