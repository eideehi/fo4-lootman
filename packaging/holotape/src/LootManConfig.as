package {
    import flash.display.MovieClip;
    import flash.display.Shape;
    import flash.display.Sprite;
    import flash.display.Stage;
    import flash.events.Event;
    import flash.events.KeyboardEvent;
    import flash.events.MouseEvent;
    import flash.text.TextField;
    import flash.text.TextFormat;
    import flash.ui.Keyboard;
    import flash.utils.getTimer;

    public dynamic class LootManConfig extends MovieClip {
        public var BGSCodeObj:Object = {};
        public var IsMiniGame:Boolean = true;
        public var UseOwnCursor:Boolean = true;

        private const WIDTH:int = 826;
        private const HEIGHT:int = 700;
        private const ROW_TOP:int = 142;
        private const ROW_STEP:int = 56;
        // choice() insets each bracket 4 px. All right controls share the same outer edges.
        private const COLUMN:int = 220;
        private const GAP:int = 12;
        private const LABEL_X:int = 87;
        private const FIELD_W:int = COLUMN + 8;
        private const FIELD_X:int = 760 - FIELD_W;
        private const MAIN_X:int = FIELD_X - GAP - COLUMN;
        private const SLIDER_LEFT:int = MAIN_X + 16;
        private const SLIDER_RIGHT:int = MAIN_X + FIELD_W - 16;
        private const BACKGROUND:uint = 0x080F0D;
        private const PANEL:uint = 0x0C1915;
        private const VISIBLE_ROWS:int = 6;
        private const PRIMARY_INDEX:int = VISIBLE_ROWS + 1;
        private const BACK_INDEX:int = VISIBLE_ROWS + 2;
        private const VALUE_COUNT:int = 69;
        private const HOTKEY_FIRST:int = 64;
        private const UTILITY_FIRST:int = 59;
        private const UTILITY_LAST:int = 63;
        private const READY_WAIT_MS:int = 5000;
        private const WRITE_WAIT_MS:int = 1100;
        private const CLOSE_Y:int = 576;
        private const CLOSE_H:int = 40;
        private const OPTION_ARROW_W:int = 28;
        private const OPTION_PREV:int = FIELD_X - 7;
        private const OPTION_NEXT:int = FIELD_X + FIELD_W + 7 - OPTION_ARROW_W;
        private const ARROW_PAD:int = 24;
        private const LINE:uint = 0x315947;
        private const MUTED:uint = 0x9ECCB5;
        private const BRIGHT:uint = 0xE7FFF4;
        private const MINT:uint = 0xB0FFCE;
        private const FONT:String = "$MAIN_Font";

        private var group:Object;
        private var parents:Array = [];
        // Selection is local to the visible rows. Footer indices never collide with item IDs.
        private var scrollOffset:int = 0;
        private var resetItems:Array;
        private var resetDone:int = 0;
        private var rows:Array = [];
        private var confirmation:Object;
        private var confirmationOpened:int = 0;
        private var confirmationEntryKey:int = 0;
        private var confirmationRow:int = 0;
        private var actionPress:Boolean = false;
        private var closeAfterActionAt:int = 0;
        private var history:RecentLoot;
        private var rules:ItemRules;
        private var ruleSerial:int = 0;
        private var ruleDeadline:int = 0;
        private var searchInput:SearchInput;
        private var drawnBegin:int;
        private var drawnEnd:int;
        private var drawnCaret:int;
        private var drawnScroll:int;
        private var searchEnded:int = -1000;
        private var historyView:int = 0;
        private var historyDeadline:int = 0;
        private var japaneseSerial:int = 0;
        // Nonzero request while waiting, zero while Space can restore the reading.
        private var conversion:Object;
        private var utilityProgress:Object;

        private var confirmed:Array = [];
        private var displayed:Array = [];
        private var pending:Object = {};
        // An unbind can free a key for another slot. Preserve intermediate
        // clears even when a swap changes the same slot twice before an ACK.
        private var bindingWrites:Array = [];
        private var inFlight:Object;
        public var ltSession:int = 0;
        private var nextRequest:int = 0;
        private var readySince:int = 0;
        private var status:int = 0;
        private var busyUtility:Boolean = false;
        private var unsynced:Boolean = false;
        private var notice:String = "";

        private var selected:int = 0;
        private var repeatButton:int = 0;
        private var repeatAt:int = 0;
        private var frameCount:int = 0;
        private var initialized:Boolean = false;
        private var dragging:Boolean = false;
        private var pressedControl:String = "";
        private var pressedRow:int = -1;
        private var dragEntry:Object;
        private var mouseHeld:Boolean = false;
        private var mouseSource:String = "";
        private var mouseButtons:Object = {};
        private var mouseWaitRelease:Boolean = false;
        private var mouseReadyAt:int = getTimer() + 160;
        private var lastClickTime:int = -1000;
        private var lastDirectMouseTime:int = -1000;
        private var pointerX:Number = 0;
        private var pointerY:Number = 0;
        private var sampledMouseX:Number = NaN;
        private var sampledMouseY:Number = NaN;
        private var lastAction:String = "";
        private var lastInput:String = "";
        private var lastActionTime:int = -1000;
        private var commonConfirmAt:int = -1;
        private var lastKeyboardConfirm:int = -1000;
        private var commonClick:Boolean = false;

        private var commonClickX:Number = 0;
        private var commonClickY:Number = 0;
        private var commonEnterReleased:Boolean = false;
        private var pausedByGame:Boolean = false;
        private function get inputPaused():Boolean {
            return pausedByGame || resetItems != null;
        }
        private var pressedKeys:Object = {};
        private var pressedEvents:Object = {};
        // The movie and Papyrus can see the same D-pad press several seconds apart.
        // Prefer the movie for the lifetime of this tape, independently for each axis.
        private var commonVertical:Boolean = false;
        private var commonHorizontal:Boolean = false;
        private var heldDirections:Object = {};
        private var directionHeld:int = 0;
        private var directionSince:int = 0;
        private var directionNext:int = 0;
        private var firstStepDirection:int = 0;
        private var firstStepAt:int = -1000;
        private var firstStepBase:Number = 0;
        private var firstStepAmount:Number = 0;
        private var rawShift:Boolean = false;
        private var rawCtrl:Boolean = false;
        private var rawModifierKeys:Object = {};
        private var modifierKeys:Object = {};
        private var capturing:Boolean = false;
        private var soloCandidate:int = 0;
        private var multipleMods:Boolean = false;
        private var rawAlt:Boolean = false;
        private var captureStarted:int = 0;
        private var captureEntryKey:int = 0;
        private var captureEntryReleased:Boolean = false;
        private var captureEnded:int = -1000;
        private var capturedKey:int = 0;
        private var deviceKnown:Boolean = false;
        private var padGuardUntil:int = -1000;
        private var padActive:Boolean = false;
        private var padButtons:Object = {};
        private var stickAction:String = "";
        private var lastStickSample:int = -1000;
        private var stickNext:int = 0;
        private var waitHorizontalRelease:Boolean = false;
        private var stickSince:int = 0;
        private var physicalKey:int = 0;
        private var closing:Boolean = false;
        private var closeDeadline:int = 0;
        // Keep A owned by the tape until its actual release. The inventory
        // underneath can otherwise interpret the same button as Play.
        private var closePress:int = -1;
        private var closeRelease:int = -1;
        private var releaseFrame:int = 0;
        private var releaseHint:Boolean = false;

        private var backdrop:Sprite = new Sprite();
        private var chrome:Sprite = new Sprite();
        private var chromeTiles:Vector.<Shape> = new Vector.<Shape>();
        private var tileMetrics:Array = [];
        private var nextChromeTile:int = 0;
        private var words:Sprite = new Sprite();
        private var pointer:Sprite = new Sprite();
        private var textFields:Array = [];
        private var nextTextField:int = 0;
        private var inputStage:Stage;

        public function LootManConfig() {
            addChild(backdrop);
            addChild(chrome);
            words.mouseEnabled = false;
            words.mouseChildren = false;
            addChild(words);
            searchInput = new SearchInput(editSearch, new TextFormat(FONT, 24, BRIGHT));
            searchInput.x = 302;
            searchInput.y = 72;
            searchInput.width = 326;
            searchInput.height = 34;
            // Keep the native hit area, focus and selection. The holotape can
            // accept edits without painting the glyphs of an INPUT field.
            searchInput.alpha = 0;
            addChild(searchInput);
            addChild(pointer);
            pointer.visible = false;
            drawBackdrop();
            drawPointer();
            readySince = getTimer();
            loadRows();
            render();
            addEventListener(Event.ADDED_TO_STAGE, attach);
            addEventListener(Event.REMOVED_FROM_STAGE, detach);
            addEventListener(Event.ENTER_FRAME, tick);
            if (stage) {
                attach(null);
            }
        }

        private function attach(event:Event):void {
            if (inputStage || !stage) return;
            inputStage = stage;
            inputStage.addEventListener(KeyboardEvent.KEY_DOWN, onKey);
            inputStage.addEventListener(KeyboardEvent.KEY_UP, onKeyUp);
            inputStage.addEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
            inputStage.addEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
            inputStage.addEventListener(MouseEvent.MOUSE_UP, onMouseUp);
            inputStage.addEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
            inputStage.addEventListener(Event.MOUSE_LEAVE, onMouseLeave);
            resumeSearch();
        }

        private function detach(event:Event):void {
            conversion = null;
            searchInput.end();
            if (!inputStage) {
                return;
            }
            inputStage.removeEventListener(KeyboardEvent.KEY_DOWN, onKey);
            inputStage.removeEventListener(KeyboardEvent.KEY_UP, onKeyUp);
            inputStage.removeEventListener(MouseEvent.MOUSE_MOVE, onMouseMove);
            inputStage.removeEventListener(MouseEvent.MOUSE_DOWN, onMouseDown);
            inputStage.removeEventListener(MouseEvent.MOUSE_UP, onMouseUp);
            inputStage.removeEventListener(MouseEvent.MOUSE_WHEEL, onWheel);
            inputStage.removeEventListener(Event.MOUSE_LEAVE, onMouseLeave);
            inputStage = null;
        }

        private function sendWrite():void {
            if (!this["f4se"] || !this["f4se"].SendExternalEvent || !inFlight) return;
            if (inFlight.action) {
                this["f4se"].SendExternalEvent("LTMN_ConfigAction", String(inFlight.action),
                    ltSession, int(inFlight.request));
            } else {
                this["f4se"].SendExternalEvent("LTMN_ConfigChange", int(inFlight.index),
                    Number(inFlight.value), ltSession, int(inFlight.request));
            }
        }

        public function ltSessionButton(token:int, key:int, down:Boolean):void {
            if (closing || closeDeadline || inputPaused || closeAfterActionAt) return;
            if (!initialized) {
                if (key != 277 && !(key == 276 && selected == BACK_INDEX)) return;
            } else if (token != ltSession) {
                return;
            }
            physicalButton(key, down);
        }

        private function tick(event:Event):void {
            frameCount++;
            if (closing) return;
            if (!initialized && (frameCount == 1 || frameCount == 15 || frameCount % 30 == 0) && this["f4se"] && this["f4se"].SendExternalEvent) {
                this["f4se"].SendExternalEvent("LTMN_ConfigReady", "v1");
            }
            var now:int = getTimer();
            if (closeAfterActionAt) {
                if (now >= closeAfterActionAt) closeTape();
                return;
            }
            if (rules && rules.request && now >= ruleDeadline) {
                rules.fail(local("No response. Go back and check the list.", "応答なし。戻って一覧を確認してください。"));
                showSearch(0);
            }
            if (history && history.loading && historyDeadline && now >= historyDeadline) {
                historyDeadline = 0;
                history.message(local("No response. Go back and reopen history.", "応答なし。戻って履歴を開き直してください。"));
                loadRows();
                render();
            }
            if (utilityProgress && !utilityProgress.done) advanceUtility(now);
            if (!initialized && !unsynced && now - readySince >= READY_WAIT_MS) {
                unsynced = true;
                render();
            }
            samplePointer();
            if (!inputPaused && closeDeadline == 0) {
                if (history && history.editing) {
                    searchInput.flush();
                    // Moving the caret or selecting with the mouse emits no CHANGE.
                    if (drawnBegin != searchInput.selectionBeginIndex || drawnEnd != searchInput.selectionEndIndex
                            || drawnCaret != searchInput.caretIndex || drawnScroll != searchInput.scrollH) render();
                    if (conversion && conversion.request && now >= conversion.deadline)
                        ltJapanese(ltSession, historyView, conversion.request);
                }
                if (closePress >= 0) {
                    if (closeRelease >= 0) {
                        if (now - closeRelease >= 220 && frameCount - releaseFrame >= 2) {
                            requestClose();
                            return;
                        }
                    } else if (now - closePress >= 8000) {
                        // A lost key-up must never dismiss the tape or block retry.
                        cancelClosePress();
                        delete padButtons[276];
                        render();
                    } else if (!releaseHint && now - closePress >= 350) {
                        releaseHint = true;
                        render();
                    }
                }
                if (capturing && !captureEntryReleased && now - captureStarted > 6000) {
                    delete padButtons[276];
                    cancelCapture();
                }
                if (commonConfirmAt >= 0 && now >= commonConfirmAt) {
                    commonConfirmAt = -1;
                    if (commonClick) {
                        if (now - lastDirectMouseTime >= 350) {
                            mouseButton(commonClickX, commonClickY, true, "Accept");
                            mouseButton(commonClickX, commonClickY, false, "Accept");
                        }
                    } else {
                        var confirmKey:int = Keyboard.ENTER;
                        act("confirm", "menu", confirmKey);
                        if (commonEnterReleased) {
                            releaseEntryKey(confirmKey);
                        }
                    }
                }
                if (repeatButton && now >= repeatAt) {
                    var move:String = repeatButton == 267 ? "down" : "up";
                    if (!usingPad() || capturing || !padButtons[repeatButton]
                            || (commonVertical && !pressedEvents[move])
                            || (move == "down" ? selected >= VISIBLE_ROWS : (selected == 0 && (confirmation || scrollOffset == 0)))) {
                        repeatButton = 0;
                    } else {
                        act(move, "pad");
                        repeatAt = now + 145;
                    }
                }
                if (directionHeld != 0 && selectedType("slider") && !capturing && now >= directionNext) {
                    var duration:int = now - directionSince;
                    var boost:int = duration >= 2300 ? 5 : (duration >= 1100 ? 2 : 1);
                    adjust(directionHeld, boost);
                    directionNext = now + (duration >= 2300 ? 60 : (duration >= 1100 ? 90 : 130));
                }
            }
            if (initialized) {
                if (inFlight && now - inFlight.since >= WRITE_WAIT_MS) {
                    if (!inFlight.retried) {
                        inFlight.retried = true;
                        inFlight.since = now;
                        sendWrite();
                    } else if (!unsynced) {
                        if (resetItems) endReset(false);
                        unsynced = true;
                        closeDeadline = 0;
                        if (inFlight.action) ltUtilityResult(ltSession, inFlight.request, 0);
                        render();
                    }
                }
                dispatchPending(now);
                if (closeDeadline > 0) {
                    if (!hasWrites()) closeTape();
                    else if (now >= closeDeadline) {
                        closeDeadline = 0;
                        unsynced = true;
                        render();
                    }
                }
            }
        }

        public function ltUpdate(token:int, gamepad:Boolean, state:int, utilityBusy:Boolean,
                ...values):Boolean {
            if (closing || initialized || token <= 0) return false;
            // Keep the original numeric slots stable. Only new quests append the NOTE title.
            var title:String = values.length == VALUE_COUNT + 1 ? String(values.pop()) : "";
            if (values.length != VALUE_COUNT) return false;
            for each (var value:* in values) {
                if (value === null || !isFinite(Number(value))) return false;
            }
            HoloCatalog.select(title);
            loadRows();
            ltSession = token;
            status = state;
            busyUtility = utilityBusy;
            if (!deviceKnown) padActive = gamepad;
            if (padActive) pointer.visible = false;
            for (var id:int = 0; id < VALUE_COUNT; id++) {
                confirmed[id] = displayed[id] = readNumber(values[id]);
            }
            initialized = true;
            unsynced = false;
            render();
            return true;
        }

        public function ltAck(token:int, request:int, actual:Number, accepted:Boolean):Boolean {
            if (closing || token != ltSession || !inFlight || inFlight.request != request) return false;
            var finished:Object = inFlight;
            inFlight = null;
            var expired:Boolean = unsynced;
            unsynced = false;
            // Papyrus requires a true return to run or schedule an action.
            // Consume the sequence number, but never authorize after timeout.
            if (expired && finished.action) {
                notice = local("Action timed out", "操作を中止しました");
                render();
                return false;
            }
            if (finished.action == "ScrapItems" || finished.action == "MoveItems") {
                // Do not authorize a late action after the user saw a timeout.
                if (!utilityProgress || utilityProgress.done) return false;
                if (!accepted) ltUtilityResult(token, request, 0);
                return true;
            }
            if (finished.action) {
                if (accepted) {
                    // Keep the input with the movie while it closes.
                    closeAfterActionAt = getTimer() + 220;
                    return true;
                }
                notice = local("Action unavailable", "操作を実行できません");
            } else {
                var id:int = int(finished.index);
                if (isFinite(actual)) confirmed[id] = readNumber(actual);
                if (pending.hasOwnProperty(id) && pending[id].value == confirmed[id]) delete pending[id];
                if (!hasPending(id)) displayed[id] = confirmed[id];
                if (resetItems) {
                    if (!accepted || !isFinite(actual) || resetItems[resetDone].id != id
                            || confirmed[id] != finished.value) {
                        endReset(false);
                    } else {
                        resetDone++;
                        if (resetDone == resetItems.length) endReset(true);
                        else writeNextDefault();
                    }
                } else if (!accepted) {
                    notice = id >= HOTKEY_FIRST ? local("Binding rejected", "キーを割り当てられません")
                        : local("Change rejected", "設定を変更できません");
                    closeDeadline = 0;
                } else if (closeDeadline) {
                    closeDeadline = getTimer() + 3 * WRITE_WAIT_MS;
                }
            }
            render();
            return true;
        }

        public function ltUtilityResult(token:int, request:int, outcome:int):void {
            if (closing || token != ltSession || !utilityProgress || utilityProgress.request != request || utilityProgress.outcome >= 0) return;
            utilityProgress.outcome = outcome;
            advanceUtility(getTimer());
        }

        private function advanceUtility(now:int):void {
            var elapsed:int = now - utilityProgress.start;
            var done:Boolean = utilityProgress.outcome >= 0 ? (utilityProgress.outcome != 1 || elapsed >= 900) : elapsed >= 8000;
            // The last segment means the synchronous game call has actually returned.
            var cells:int = done && utilityProgress.outcome == 1 ? 5 : Math.min(4, 1 + int(elapsed / 180));
            if (cells == utilityProgress.cells && !done) return;
            utilityProgress.cells = cells;
            utilityProgress.done = done;
            if (group == utilityProgress.owner) render();
        }

        private function drawUtility():void {
            var color:uint = utilityProgress.done && utilityProgress.outcome != 1 ? MUTED : MINT;
            brackets(65, 526, 450, color);
            for (var i:int = 0; i < 5; i++) {
                var full:Boolean = i < utilityProgress.cells;
                rect(chrome, 80 + 85 * i, full ? 517 : 524, 79, full ? 18 : 4, full ? color : LINE);
            }
            var text:String = local("Running", "実行中");
            if (utilityProgress.done) {
                switch (utilityProgress.outcome) {
                    case 1: text = local("Complete", "完了"); break;
                    case 2: text = local("No workshop", "作業台なし"); break;
                    case 0: text = local("Unavailable", "実行不可"); break;
                    default: text = local("Result unknown", "結果不明");
                }
            }
            choice(FIELD_X, 526, FIELD_W, text, 21, color, PANEL);
        }

        public function ltHistory(token:int, view:int, ...records):void {
            if (closing || token != ltSession || !history || !history.loading || view != historyView) return;
            history.receive(records);
            loadRows();
            render();
        }

        public function get ltJapaneseView():int {
            return !closing && history && history.readingsRequested ? historyView : 0;
        }

        public function get ltJapaneseRequest():int {
            return ltJapaneseView && conversion ? conversion.request : 0;
        }

        public function ltJapanese(token:int, view:int, request:int, ...results):void {
            if (token != ltSession || !view || view != ltJapaneseView) return;
            if (!request) {
                // A late reading can insert results before the selected item.
                // Preserve its visible row and leave any active input untouched.
                var current:Object = selectedEntry;
                history.receiveReadings(results);
                if (current && current.type == "loot") {
                    var index:int = entries.indexOf(current);
                    if (index >= 0) {
                        scrollOffset = Math.max(0, Math.min(maxOffset, index - selected));
                        selected = index - scrollOffset;
                    }
                }
                loadRows();
                render();
                return;
            }
            if (request != ltJapaneseRequest) return;
            if (!history.editing || inputPaused || history.draft != conversion.source || searchInput.hasPendingEdit) {
                conversion = null;
                return;
            }
            var source:String = conversion.source;
            var result:String = results.length && results[0] ? String(results[0]) : "";
            var replacement:String = conversion.prefix + result;
            if (!result || replacement.length > RecentLoot.MAX_QUERY || replacement == source) {
                changeQuery(source + " ");
                return;
            }
            changeQuery(replacement);
            conversion = {request:0, source:source};
        }

        private function convertSpace():Boolean {
            if (!HoloCatalog.JA || !history.kanaMode || !history.canConvert) return false;
            if (conversion) {
                if (conversion.literal) return false;
                changeQuery(conversion.source);
                // A third Space after conversion and undo inserts a literal space.
                conversion = {request:0, literal:true};
                return true;
            }
            // Convert the trailing reading only, preserving any literal prefix.
            var source:String = history.committedDraft;
            var start:int = source.length;
            while (start > 0) {
                var code:int = source.charCodeAt(start - 1);
                if (code != 0x30FC && (code < 0x3041 || code > 0x3096)) break;
                start--;
            }
            if (start == source.length) return false;
            changeQuery(source);
            conversion = {request:++japaneseSerial, source:source, prefix:source.substring(0, start),
                deadline:getTimer() + 4500};
            this["f4se"].SendExternalEvent("LTMN_ConfigJapanese", ltSession, historyView,
                conversion.request, source.substr(start), int(history.skipped));
            return true;
        }

        private function requestRules(focus:int, index:int = -1):void {
            rules.focus = focus;
            // Removing the last row can invalidate the current page. Keep the save result.
            if (index >= 0) rules.page = 0;
            rules.begin(++ruleSerial, index);
            ruleDeadline = getTimer() + READY_WAIT_MS;
            showSearch(0);
            this["f4se"].SendExternalEvent("LTMN_ConfigRules", ltSession, rules.request,
                rules.path, int(rules.adding), rules.query, rules.page, index);
        }

        public function ltAuthorizeRule(token:int, request:int, path:String, mode:int, index:int):Boolean {
            if (closing || !rules || rules.authorized || !request || token != ltSession || request != rules.request
                    || path != rules.path || mode != int(rules.adding) || index < 0 || index != rules.pending
                    || getTimer() >= ruleDeadline) return false;
            rules.authorized = true;
            return true;
        }

        public function ltRules(token:int, request:int, outcome:int, ...records):void {
            if (closing || !rules || !request || token != ltSession || request != rules.request) return;
            if (!rules.receive(outcome, records)) {
                requestRules(0);
                return;
            }
            showSearch(rules.focus);
        }

        private function openRules(entry:Object):void {
            parents.push({group:group, offset:scrollOffset, selected:selected});
            changeSelection(0);
            rules = new ItemRules(entry, local);
            group = rules;
            requestRules(0);
        }

        private function openHistory(entry:Object):void {
            parents.push({group:group, offset:scrollOffset, selected:selected});
            changeSelection(0);
            scrollOffset = 0;
            history = new RecentLoot(entry, local);
            group = history;
            loadRows();
            historyDeadline = getTimer() + READY_WAIT_MS;
            this["f4se"].SendExternalEvent("LTMN_ConfigHistory", ltSession, ++historyView, int(history.skipped));
        }

        private function showSearch(row:int):void {
            repeatButton = directionHeld = 0;
            scrollOffset = 0;
            selected = row;
            loadRows();
            render();
        }

        private function changeQuery(value:String, row:int = 0):void {
            conversion = null;
            history.change(value);
            searchInput.sync(history.draft);
            showSearch(row < history.entries.length ? row : 0);
        }

        private function resumeSearch(entryKey:int = 0):void {
            if (!history || !history.editing || inputPaused || closing) return;
            searchInput.begin(inputStage, this["f4se"], history.draft, entryKey);
        }

        private function editSearch(value:String, caret:int = -1):void {
            if (!history || !history.editing || inputPaused || closing) return;
            commonConfirmAt = -1;
            useDevice(false);
            // Both a native character and a physical-key fallback arrive here.
            if (value == history.draft + " " && convertSpace()) return;
            conversion = null;
            var position:int = history.typeText(value, caret);
            searchInput.sync(history.draft, position);
            showSearch(0);
        }

        private function toggleInputMode():void {
            searchInput.flush(true);
            conversion = null;
            history.toggleKana();
            searchInput.sync(history.draft);
            showSearch(0);
        }

        private function finishSearch(apply:Boolean):void {
            if (apply) searchInput.flush(true);
            conversion = null;
            searchInput.end();
            searchEnded = getTimer();
            commonConfirmAt = -1;
            history.finish(apply);
            if (rules) {
                group = rules;
                var term:String = history.query;
                history = null;
                if (apply && rules.query != term) {
                    rules.query = term;
                    rules.page = 0;
                    requestRules(1);
                    return;
                }
            }
            showSearch(1);
        }

        public function get ltKeyboardInput():Boolean {
            return !closeAfterActionAt && (capturing || usingPad() || physicalKey != 0);
        }

        private function local(english:String, japanese:String):String {
            return HoloCatalog.JA ? japanese : english;
        }

        private function get entries():Array {
            return group ? group.entries : HoloCatalog.groups;
        }

        private function get maxOffset():int {
            return Math.max(0, entries.length - VISIBLE_ROWS);
        }

        private function get selectedEntry():Object {
            return selected >= 0 && selected < rows.length ? rows[selected] : null;
        }

        private function selectedType(type:String):Boolean {
            return selectedEntry != null && selectedEntry.type == type;
        }

        private function loadRows():void {
            rows = confirmation ? [
                {type:"cancel", label:local("Cancel", "キャンセル"), help:""},
                {type:"execute", label:confirmation.type == "reset" ? local("Restore defaults", "初期値に戻す") : local("Confirm", "実行する"), help:""}
            ] : entries.slice(scrollOffset, scrollOffset + VISIBLE_ROWS);
        }

        private function isSetting(entry:Object):Boolean {
            return entry != null && entry.hasOwnProperty("defaultValue");
        }

        private function showReset():Boolean {
            if (confirmation || capturing || !group || !initialized || status != 0) return false;
            for each (var item:Object in entries) {
                if (isSetting(item) && canEdit(item)) return true;
            }
            return false;
        }

        private function changedSettings():Array {
            var changed:Array = [];
            for each (var item:Object in entries) {
                if (isSetting(item) && canEdit(item) && displayed[item.id] != normalize(item, item.defaultValue)) {
                    changed.push(item);
                }
            }
            return changed;
        }

        private function resetLabel():String {
            return local("Reset category", "カテゴリ初期化");
        }

        private function resetQuestion():String {
            return local("Restore defaults for “" + group.label + "”, including items outside the visible list?",
                "「" + group.label + "」の設定を、表示範囲外も含めて初期値に戻しますか？");
        }

        private function resetSummary():String {
            if (resetItems) return local("Saving changes…", "書き込み中…");
            var changed:Array = changedSettings();
            if (!changed.length) return local("Already at defaults.", "すべて初期値です。");
            if (changed[0].type == "hotkey") {
                return local("Bindings to clear: " + changed.length, "ホットキーの割り当てを " + changed.length + " 件解除します。");
            }
            var summary:String = local("Settings to reset: " + changed.length, "変更対象 " + changed.length + " 件");
            for each (var item:Object in changed) {
                if (item.name == "LogLevel") summary += local("    Log level affects all saves.", "　ログレベルは全セーブに反映されます。");
            }
            return summary;
        }

        private function resetSelected():void {
            if (dragging || mouseHeld || capturing || confirmation || !isSetting(selectedEntry)
                    || !canEdit(selectedEntry)) return;
            directionHeld = firstStepDirection = 0;
            commonConfirmAt = -1;
            commit(selectedEntry, selectedEntry.defaultValue);
        }

        // Start only with an empty write queue. Each acknowledged value unlocks
        // the next one, so rejection or timeout never sends the rest of the list.
        private function resetCategory():void {
            resetItems = changedSettings();
            resetDone = 0;
            dismissConfirmation();
            resetInput();
            writeNextDefault();
        }

        private function writeNextDefault():void {
            var item:Object = resetItems[resetDone];
            commit(item, item.defaultValue);
            // No queued request means no ACK or timeout that could unlock input.
            if (!hasPending(item.id)) {
                endReset(false);
                render();
                return;
            }
            flushEntry(item);
        }

        private function endReset(success:Boolean):void {
            notice = success ? local("Defaults restored", "初期化しました")
                : local("Reset stopped ", "初期化中断 ") + resetDone + "/" + resetItems.length;
            resetItems = null;
        }

        private function isUtility(entry:Object):Boolean {
            return (entry.id >= UTILITY_FIRST && entry.id <= UTILITY_LAST)
                || entry.name == "MoveItems" || entry.name == "ScrapItems";
        }

        private function canEdit(entry:Object):Boolean {
            if (entry.type == "cancel") return true;
            if (!initialized || closeAfterActionAt) return false;
            if (entry.type == "group") return true;
            if (entry.type == "history") return status == 0;
            if (entry.type == "rulePath") return status == 0 && !unsynced && !hasWrites();
            if (rules && (rules.request || entry.type == "message")) return false;
            if (history) return entry.type == "category" || entry.type == "search" || entry.type == "inputMode"
                || entry.type == "letters" || entry.type == "erase" || entry.type == "clearSearch";
            if (unsynced || (utilityProgress && !utilityProgress.done)) return false;
            if (inFlight && inFlight.action) return false;
            if (entry.type == "execute") {
                if (hasWrites()) return false;
                entry = confirmation;
            }
            if (entry.type == "reset") return status == 0 && changedSettings().length > 0;
            if (entry.type == "status") return false;
            if (isUtility(entry) && busyUtility) return false;
            if (entry.name == "Install") return status == 1;
            if (entry.name == "Uninstall") return status == 0 || status == 4;
            return status == 0;
        }

        private function normalize(entry:Object, value:Number):Number {
            switch (entry.type) {
                case "slider":
                    var stepped:Number = entry.min + Math.round((value - entry.min) / entry.fineStep) * entry.fineStep;
                    return Math.max(entry.min, Math.min(entry.max, Number(stepped.toFixed(6))));
                case "dropdown":
                    return Math.max(0, Math.min(entry.options.length - 1, Math.round(value)));
                case "hotkey":
                    return Math.max(0, Math.min(4095, Math.round(value)));
                default:
                    return value > 0 ? 1 : 0;
            }
        }

        private function commit(entry:Object, value:Number):void {
            if (!entry || !canEdit(entry) || closeDeadline || !isFinite(value)) return;
            var id:int = int(entry.id);
            value = normalize(entry, value);
            if (entry.type == "hotkey" && value != 0 && duplicateBinding(id, value)) {
                notice = local("Key already assigned", "すでに割り当て済みです");
                render();
                return;
            }
            if (displayed[id] != value) {
                notice = "";
                displayed[id] = value;
                var baseline:Number = inFlight && inFlight.index === id ? inFlight.value : confirmed[id];
                if (entry.type == "hotkey") {
                    bindingWrites.push({index:id, value:value});
                } else if (value == baseline) {
                    delete pending[id];
                } else {
                    var delay:int = entry.type == "slider" ? 145 : (entry.type == "dropdown" ? 185 : 45);
                    var due:int = getTimer() + delay;
                    if (pending.hasOwnProperty(id)) due = Math.min(due, pending[id].due);
                    pending[id] = {value:value, due:due};
                }
            }
            render();
        }

        private function duplicateBinding(except:int, value:Number):Boolean {
            for (var id:int = HOTKEY_FIRST; id < VALUE_COUNT; id++) {
                if (id != except && displayed[id] == value) return true;
            }
            return false;
        }

        private function readNumber(value:*):Number {
            // Discard float32 noise from a snapshot or acknowledgement (e.g. 200.05 m).
            return Number(Number(value).toFixed(2));
        }

        private function numeric(value:Number, unit:String):String {
            return String(Number(value.toFixed(2))) + (unit || "");
        }

        private function stateText():String {
            switch (status) {
                case 1: return local("Not installed", "未導入");
                case 2: return local("Initializing", "初期化中");
                case 3: return local("Uninstalled", "アンインストール済み");
                case 6: return local("Action pending", "実行待ち");
                case 4:
                case 5: return local("Native plugin missing", "ネイティブプラグインなし");
                default: return local("Installed", "導入済み");
            }
        }

        private function displayValue(entry:Object):String {
            if (!initialized) return "—";
            if (entry.type == "status") return stateText();
            var value:Number = displayed[entry.id];
            switch (entry.type) {
                case "slider": return numeric(value, entry.unit);
                case "dropdown": return value >= 0 && value < entry.options.length
                    ? String(entry.options[int(value)]) : "—";
                case "hotkey": return HotkeyLabels.label(int(value));
                default: return value == 1 ? "ON" : "OFF";
            }
        }

        private function drawBackdrop():void {
            rect(backdrop, 0, 0, WIDTH, HEIGHT, BACKGROUND);
            // Fixed geometry, independent of the widths of Japanese and Latin glyphs.
            rect(backdrop, 28, 42, 770, 628, MUTED);
            rect(backdrop, 30, 44, 766, 624, PANEL);
            rect(backdrop, 52, 24, 160, 38, PANEL);
            rect(backdrop, 60, 24, 144, 38, MINT);
            rect(backdrop, 30, 121, 766, 2, MUTED);
            rect(backdrop, 30, 489, 766, 2, MUTED);
            rect(backdrop, 30, 626, 766, 2, MUTED);
        }

        private function drawPointer():void {
            pointer.mouseEnabled = false;
            pointer.mouseChildren = false;
            var pixels:Array = [
                "#........",
                "##.......",
                "#+#......",
                "#++#.....",
                "#+++#....",
                "#++++#...",
                "#+++++#..",
                "#+++####.",
                "#+#++#...",
                "##.#++#..",
                "#...#+#..",
                ".....#..."
            ];
            for (var row:int = 0; row < pixels.length; row++) {
                var cells:String = pixels[row];
                for (var col:int = 0; col < cells.length; col++) {
                    var pixel:String = cells.charAt(col);
                    if (pixel != ".") {
                        tile(pointer, col * 2, row * 2, 2, 2, pixel == "+" ? MINT : BACKGROUND);
                    }
                }
            }
        }

        private function tile(layer:Sprite, x:Number, y:Number, w:Number, h:Number,
                color:uint, angle:Number = 0):void {
            if (w <= 0 || h <= 0) return;
            var index:int = layer == chrome ? nextChromeTile++ : -1;
            var shape:Shape;
            if (index >= 0 && index < chromeTiles.length) {
                shape = chromeTiles[index];
            } else {
                shape = new Shape();
                layer.addChild(shape);
                if (index >= 0) chromeTiles.push(shape);
            }
            var last:Object = index >= 0 ? tileMetrics[index] : null;
            if (!last || last.w != w || last.h != h || last.color != color) {
                shape.graphics.clear();
                shape.graphics.beginFill(color);
                shape.graphics.drawRect(0, 0, w, h);
                shape.graphics.endFill();
                if (index >= 0) tileMetrics[index] = {w:w, h:h, color:color};
            }
            shape.rotation = angle;
            shape.x = x;
            shape.y = y;
            shape.visible = true;
        }

        private function rect(layer:Sprite, x:Number, y:Number, w:Number, h:Number,
                fill:uint, border:Number = -1):void {
            if (border >= 0) {
                tile(layer, x, y, w, h, uint(border));
                tile(layer, x + 1, y + 1, w - 2, h - 2, fill);
            } else {
                tile(layer, x, y, w, h, fill);
            }
        }

        private function put(value:String, x:Number, y:Number, width:Number, size:int,
                color:uint = BRIGHT, bold:Boolean = false, align:String = "left"):void {
            var field:TextField = textFields[nextTextField];
            if (!field) {
                field = new TextField();
                field.selectable = false;
                field.mouseEnabled = false;
                words.addChild(field);
                textFields[nextTextField] = field;
            }
            nextTextField++;
            field.x = x;
            field.y = y;
            field.width = width;
            field.height = size + 10;
            field.defaultTextFormat = new TextFormat(FONT, size, color, bold,
                null, null, null, null, align);
            field.text = value;
            field.visible = true;
        }

        private var ruler:TextField = new TextField();

        private function measure(value:String, size:int, bold:Boolean):Number {
            ruler.defaultTextFormat = new TextFormat(FONT, size, BRIGHT, bold);
            ruler.text = value;
            return ruler.textWidth;
        }

        private function fitSize(value:String, width:int, size:int, minimum:int):int {
            while (size > minimum && measure(value, size, false) > width) size -= 2;
            return size;
        }

        private function rowLabel(value:String, y:int, pair:Boolean, ink:uint, active:Boolean):void {
            var room:int = (pair ? MAIN_X : FIELD_X) + 4 - GAP - LABEL_X;
            var available:int = room - 4;
            // Use the same line breaks when the selection changes.
            for (var size:int = 24; size >= 20; size -= 2) {
                if (measure(value, size, true) <= available) {
                    put(value, LABEL_X, y + 20 - int(size / 2), room, size, ink, active);
                    return;
                }
            }
            size = 18;
            var split:int = wrapAt(value, size, available);
            if (split > 0) {
                var a:String = value.substring(0, split);
                var b:String = value.substring(split);
                if (b.charAt(0) == " ") b = b.substring(1);
                put(a, LABEL_X, y + 9 - int(size / 2), room, size, ink, active);
                put(b, LABEL_X, y + 31 - int(size / 2), room, size, ink, active);
                return;
            }
            put(value, LABEL_X, y + 11, room, 18, ink, active);
        }

        private function wrapAt(value:String, size:int, available:int):int {
            var best:int = -1;
            var score:Number = Number.MAX_VALUE;
            for (var k:int = 1; k < value.length; k++) {
                var prev:String = value.charAt(k - 1);
                var next:String = value.charAt(k);
                if (prev == " " || "、。・ー）)]ィァェッャュョ".indexOf(next) >= 0) continue;
                if (next != " " && prev.charCodeAt(0) < 128 && next.charCodeAt(0) < 128) continue;
                var a:Number = measure(value.substring(0, k), size, true);
                if (a > available) break;
                var b:Number = measure(value.substring(k + (next == " " ? 1 : 0)), size, true);
                if (b > available) continue;
                var cost:Number = Math.abs(a - b);
                if ("のをはでに、".indexOf(prev) >= 0 || next == " ") cost -= size * 6;
                if ("のをはでに・".indexOf(next) >= 0) cost += size * 4;
                if (value.substring(k - 2, k) == "最大") cost -= size * 10;
                if (prev >= "ァ" && prev <= "ー" && next >= "ァ" && next <= "ー") cost += size * 12;
                if (cost < score) {
                    score = cost;
                    best = k;
                }
            }
            return best;
        }

        private function arrow(layer:Sprite, x:Number, y:Number, direction:int,
                color:uint):void {
            var tip:Number = x - direction * 2;
            var facing:Number = direction > 0 ? 0 : 180;
            tile(layer, tip, y - 1, 8.5, 2, color, facing - 45);
            tile(layer, tip, y - 1, 8.5, 2, color, facing + 45);
        }

        private function brackets(x:int, y:int, width:int, color:uint):void {
            for (var i:int = 0; i < 2; i++) {
                var edge:int = x + (i == 0 ? 0 : width - 2);
                var end:int = i == 0 ? x : edge - 5;
                rect(chrome, edge, y - 12, 2, 25, color);
                rect(chrome, end, y - 12, 7, 2, color);
                rect(chrome, end, y + 11, 7, 2, color);
            }
        }

        private function choice(x:int, y:int, width:int, value:String, size:int,
                ink:uint, paper:uint, hover:Boolean = false):void {
            if (hover) rect(chrome, x, y - 17, width, 35, ink);
            brackets(x + 4, y, width - 8, hover ? paper : ink);
            put(value, x + 12, y - int(size / 2) - 4, width - 24, size,
                hover ? paper : ink, false, "center");
        }

        private function gauge(entry:Object, y:int, ink:uint, active:Boolean):void {
            const cells:int = 15;
            var span:int = SLIDER_RIGHT - SLIDER_LEFT;
            var fraction:Number = initialized
                ? (normalize(entry, displayed[entry.id]) - entry.min) / (entry.max - entry.min) : 0;
            var tip:int = Math.round(fraction * span);
            brackets(SLIDER_LEFT - 12, y, span + 24, ink);
            for (var n:int = 0; n < cells; n++) {
                var x:int = Math.round(n * span / cells);
                var w:int = Math.round((n + 1) * span / cells) - x - 2;
                var filled:Boolean = initialized && x < tip;
                rect(chrome, SLIDER_LEFT + x, filled ? y - 7 : y - 2,
                    w, filled ? 15 : 5, filled ? ink : (active ? LINE : MUTED));
            }
            if (initialized) rect(chrome, SLIDER_LEFT + tip - 2, y - 11, 4, 23, ink);
        }

        private function selector(y:int, value:String, options:Array, ink:uint, paper:uint, hover:String):void {
            for (var side:int = 0; side < 2; side++) {
                var left:Boolean = side == 0;
                var ax:int = left ? OPTION_PREV : OPTION_NEXT;
                var over:Boolean = hover == (left ? "optionLeft" : "optionRight");
                if (over) rect(chrome, ax, y + 7, OPTION_ARROW_W, 35, ink);
                var inset:Number = 6 + Math.SQRT2;
                arrow(chrome, left ? FIELD_X + inset : FIELD_X + FIELD_W - inset,
                    y + 24, left ? 1 : -1, over ? paper : ink);
            }
            var room:int = FIELD_W - ARROW_PAD * 2;
            var size:int = 22;
            for (var option:int = 0; option < options.length && size > 16; option++) {
                size = fitSize(options[option], room - 8, size, 16);
            }
            put(value, FIELD_X + ARROW_PAD, y + 20 - int(size / 2), room, size, ink, false, "center");
        }

        private function menuStatus():String {
            if (!initialized) {
                return unsynced ? local("Settings did not respond", "設定から応答がありません")
                    : local("Loading settings", "設定を読み込み中");
            }
            if (unsynced) {
                return inFlight && inFlight.action ? local("Action did not respond", "操作から応答がありません")
                    : local("Write did not respond", "書き込みから応答がありません");
            }
            if (rules) return history ? "" : rules.status;
            if (history && !history.loading) {
                var term:String = history.editing ? "" : history.query;
                return (term ? term.substr(-11) + "   " : "") + history.matches
                    + (history.skipped ? local(history.matches == 1 ? " entry" : " entries", " 件")
                        : local(history.matches == 1 ? " type" : " types", " 種類"));
            }
            if (resetItems) return local("Resetting ", "初期化中 ") + resetDone + "/" + resetItems.length;
            if (notice) return notice;
            if (closeDeadline || (inFlight && inFlight.action)) return local("Waiting for LootMan", "LootMan の応答待ち");
            if (capturing) return local("Waiting for input", "入力待ち");
            if (status != 0) return stateText();
            if (selectedType("slider") && modifierLabel() != "") return modifierLabel();
            if (!confirmation && maxOffset > 0) {
                return (scrollOffset + 1) + "–" + (scrollOffset + rows.length) + " / " + entries.length;
            }
            return "";
        }

        // A trailing space is editable even if the font omits it from textWidth.
        private function searchWidth(value:String):Number {
            if (!value) return 0;
            if (value.charAt(value.length - 1) == " ")
                return measure(value + "|", 24, false) - measure("|", 24, false);
            return measure(value, 24, false);
        }

        private function drawSearch():void {
            rect(chrome, 290, 69, 350, 38, PANEL);
            brackets(290, 88, 350, MINT);
            drawnBegin = searchInput.selectionBeginIndex;
            drawnEnd = searchInput.selectionEndIndex;
            drawnCaret = searchInput.caretIndex;
            drawnScroll = searchInput.scrollH;

            // Use the same dynamic labels as every other row. Crop only the
            // display, keeping whole characters and the active end in view.
            var value:String = history.draft;
            var caret:int = drawnCaret < 0 ? value.length : Math.min(value.length, drawnCaret);
            var room:int = searchInput.width - 6;
            var first:int = 0;
            var last:int = value.length;
            var offset:Number = 0;
            var total:Number = searchWidth(value);
            if (total <= room) {
                if (drawnScroll) searchInput.scrollH = 0;
            } else {
                var cursor:Number = searchWidth(value.substring(0, caret));
                var scroll:int = Math.max(0, Math.ceil(cursor - room), Math.min(drawnScroll, cursor, total - room));
                if (scroll != drawnScroll) searchInput.scrollH = scroll;
                // Locate the first complete glyph, preserving the pixel offset
                // of a partially scrolled glyph for mouse hit testing.
                var high:int = caret;
                var mid:int;
                while (first < high) {
                    mid = (first + high) >> 1;
                    if (searchWidth(value.substring(0, mid)) < scroll) first = mid + 1;
                    else high = mid;
                }
                var code:int = value.charCodeAt(first);
                if (code >= 0xDC00 && code <= 0xDFFF) first++;
                offset = searchWidth(value.substring(0, first)) - scroll;
                var low:int = caret;
                while (low < last) {
                    mid = (low + last + 1) >> 1;
                    if (offset + searchWidth(value.substring(first, mid)) > room) last = mid - 1;
                    else low = mid;
                }
                code = value.charCodeAt(last - 1);
                if (code >= 0xD800 && code <= 0xDBFF) last--;
            }
            if (first > 0) rect(chrome, 299, 82, 2, 12, MINT);
            if (last < value.length) rect(chrome, 629, 82, 2, 12, MINT);
            var left:int = drawnBegin < 0 ? caret : Math.max(first, Math.min(last, drawnBegin));
            var right:int = drawnEnd < 0 ? left : Math.max(left, Math.min(last, drawnEnd));
            var x:Number = searchInput.x + offset + 2 + searchWidth(value.substring(first, left));
            if (left == right) rect(chrome, x, 76, 2, 25, MINT);
            else rect(chrome, x, 76, searchWidth(value.substring(left, right)), 25, LINE);
            put(value.substring(first, last), searchInput.x + offset, searchInput.y, searchInput.width - offset, 24);
        }

        private function render():void {
            nextChromeTile = 0;
            nextTextField = 0;
            put("LOOTMAN", 60, 25, 144, 28, BACKGROUND, true, "center");
            var editing:Boolean = history && history.editing;
            var heading:String = !initialized && !unsynced ? "LOOTMAN" : editing ? local("Search by name", "名前で検索")
                : confirmation ? confirmation.label
                : group ? group.label : local("LootMan Settings", "自動収集設定");
            var headingWidth:int = editing ? 227 : 432;
            put(heading, 53, 67, headingWidth, fitSize(heading, headingWidth - 14, 32, 20), BRIGHT, true);
            if (editing) drawSearch();
            var caption:String = menuStatus();
            put(caption, 484, 77, 284, fitSize(caption, editing ? 112 : 276, 21, 14), MUTED, false, "right");

            var hover:String = pointerHover();
            for (var row:int = 0; row < rows.length; row++) {
                drawRow(rows[row], row, row == selected ? hover : "");
            }

            drawDescription();
            if (!confirmation && maxOffset > 0) {
                var track:int = ROW_STEP * VISIBLE_ROWS - 7;
                var thumb:int = Math.round(track * VISIBLE_ROWS / entries.length);
                rect(chrome, 782, ROW_TOP, 4, track, LINE);
                rect(chrome, 782, ROW_TOP + Math.round((track - thumb) * scrollOffset / maxOffset), 4, thumb, MINT);
            }
            if (editing) {
                // Keep the search action visible even when the letter grid scrolls.
                footerButton(PRIMARY_INDEX, MAIN_X, local("Show results", "検索結果を表示"), hover == "primary");
            } else if (showReset()) footerButton(PRIMARY_INDEX, MAIN_X, resetLabel(), hover == "primary");
            var back:Boolean = group != null || confirmation != null;
            var button:String = editing || capturing ? local("Cancel", "取消") : back ? local("Back", "戻る") : local("Close", "閉じる");
            footerButton(BACK_INDEX, FIELD_X, button, hover == "back");
            drawInputFooter(back);
            for (var j:int = nextTextField; j < textFields.length; j++) textFields[j].visible = false;
            for (var k:int = nextChromeTile; k < chromeTiles.length; k++) chromeTiles[k].visible = false;
        }

        private function drawRow(entry:Object, row:int, hover:String):void {
            var y:int = ROW_TOP + row * ROW_STEP;
            var active:Boolean = selected == row;
            if (entry.type == "letters") {
                for (var c:int = 0; c < entry.letters.length; c++) {
                    var x:int = 56 + c * 51;
                    var focus:Boolean = active && c == history.column;
                    if (focus) rect(chrome, x, y, 48, 49, MINT);
                    var ch:String = entry.letters[c];
                    put(ch == " " ? local("SP", "空白") : ch, x, y + 8, 48,
                        ch == " " ? 17 : 24, focus ? BACKGROUND : BRIGHT, focus, "center");
                }
                return;
            }
            var available:Boolean = canEdit(entry);
            var ink:uint = active ? BACKGROUND : available ? BRIGHT : MUTED;
            var paper:uint = active ? MINT : PANEL;
            if (active) {
                rect(chrome, 52, y, 722, 49, MINT);
                for (var step:int = 0; step < 5; step++) {
                    rect(chrome, 65 + 2 * step, y + 15 + 2 * step, 2, 19 - 4 * step, ink);
                }
            }
            if (entry.type == "message") {
                put(entry.label, LABEL_X, y + 9, 668, 21, ink);
                return;
            }
            rowLabel(!initialized && !unsynced ? "…" : entry.label, y, entry.type == "slider" || entry.type == "hotkey", ink, active);
            var center:int = y + 24;
            var text:String;
            switch (entry.type) {
                case "slider":
                    gauge(entry, center, ink, active);
                    text = displayValue(entry);
                    break;
                case "dropdown":
                    selector(y, displayValue(entry), entry.options, ink, paper, hover);
                    return;
                case "hotkey":
                    text = active && capturing ? bindingText() : displayValue(entry);
                    choice(MAIN_X, center, FIELD_W, text, fitSize(text, FIELD_W - 32, 22, 16),
                        ink, paper, active && capturing);
                    choice(FIELD_X, center, FIELD_W, local("Clear", "解除"), 20, ink, paper, hover == "clear");
                    return;
                case "inputMode":
                case "ruleMode":
                case "rulePage":
                case "category":
                    selector(y, entry.value, entry.options, ink, paper, hover);
                    return;
                case "search":
                case "ruleItem":
                case "loot":
                    text = entry.value;
                    break;
                case "erase":
                    text = local("Delete", "削除");
                    break;
                case "clearSearch":
                    text = local("Clear", "クリア");
                    break;
                case "rulePath":
                case "history":
                case "group":
                    text = !initialized && !unsynced ? "—" : local("Open", "開く");
                    break;
                case "button":
                    text = available ? local("Run", "実行") : "—";
                    break;
                case "cancel":
                    text = local("Back", "戻る");
                    break;
                case "execute":
                    text = local("Run", "実行");
                    break;
                default:
                    text = displayValue(entry);
            }
            choice(FIELD_X, center, FIELD_W, text, fitSize(text, FIELD_W - 32, 22, 16), ink, paper);
        }

        private function drawDescription():void {
            if (utilityProgress && utilityProgress.owner == group && !confirmation) {
                drawUtility();
                return;
            }
            if (history && history.editing) {
                var tip:String = usingPad()
                    ? local("Choose letters with the stick or D-pad. Press A to add a letter.",
                        "左スティックか十字キーで文字を選び、A で追加します。")
                    : history.entries[0].help;
                drawHelp(tip, 2);
                var confirm:String = usingPad() ? "[ X ]" : "[ Enter ]";
                put(confirm, 55, CLOSE_Y + 4, 220, 23, MINT, true, "right");
                return;
            }
            var entry:Object = confirmation ? confirmation : selectedEntry;
            var description:String = entry && entry.help ? entry.help : "";
            var hint:String = "";
            if (selected == PRIMARY_INDEX && !confirmation) {
                description = local("Restore defaults for this category, including items outside the visible list.",
                    "表示範囲外を含む、このカテゴリの設定だけを初期値に戻します。");
            }
            if (selected == BACK_INDEX && !confirmation) {
                description = group ? local("Return to the previous menu.", "前のメニューに戻ります。")
                    : local("Close the holotape settings.", "設定画面を閉じます。");
            }
            if (confirmation) {
                hint = confirmationDetails();
            } else if (selected == PRIMARY_INDEX) {
                hint = unsynced && notice ? notice : resetSummary();
            } else if (initialized && status == 6) {
                hint = local("Exit the Pip-Boy or terminal to complete the action.",
                    "操作を完了するには、Pip-Boy または端末を閉じてください。");
            } else if (initialized && status == 2) {
                hint = local("Close the holotape and play it again after LootMan initializes.",
                    "初期化が終わったら、いったん閉じて再生し直してください。");
            } else if (releaseHint) {
                hint = local("Release A to close. Move up to cancel.", "A を離すと閉じます。上で取り消し");
            } else if (capturing) {
                hint = usingPad()
                    ? (captureEntryReleased ? local("Press a button to bind.", "登録するボタンを押してください。")
                        : local("Release A before binding.", "A を離してください。"))
                    : local("Press a key or combo (Shift+P). For one modifier, press and release.",
                        "キーまたは組み合わせを入力。修飾キー単体の場合は押して離します。");
            } else if (entry && selectedType("hotkey") && canEdit(entry)) {
                hint = usingPad()
                    ? local("[ A ] Bind     [ X ] Clear", "[ A ] 登録    [ X ] 解除")
                    : local("[ Enter ] or click to bind     [ Delete ] Clear", "[ Enter ] またはクリックで登録    [ Delete ] 解除");
            } else if (entry && selectedType("slider") && canEdit(entry)) {
                var base:String = numeric(entry.step, entry.unit);
                var medium:String = numeric(entry.step * 10, entry.unit);
                var large:String = numeric(entry.step * 100, entry.unit);
                hint = usingPad()
                    ? local("Left/Right ", "左右 ") + base + "  [ LB ] " + medium + "  [ RB ] " + large
                    : local("Left/Right ", "左右 ") + base + "  [ Shift ] " + medium + "  [ Ctrl ] " + large;
                if (entry.fineStep < entry.step)
                    hint += (usingPad() ? "  [ LB+RB ] " : "  [ Alt ] ") + numeric(entry.fineStep, entry.unit);
                else hint += local("  Hold to accelerate", "  長押しで加速");
            } else if (entry && busyUtility && isUtility(entry)) {
                hint = local("Exit the Pip-Boy or terminal, then reopen the holotape.",
                    "Pip-Boy または端末を閉じ、処理後に再生し直してください。");
            } else if (entry && entry.type == "button" && hasWrites()) {
                hint = local("Wait for settings to save before running this action.", "設定の書き込み完了後に実行できます。");
            }
            if (!capturing && selectedType("hotkey")) {
                description += local(" Game controls may also respond to this key.", " ゲーム本来の操作も同時に反応する場合があります。");
            }
            drawHelp(description, hint ? 2 : 3);
            if (hint) put(hint, 54, 549, 718, fitSize(hint, 710, 20, 14), MUTED);
            if (!capturing && isSetting(entry) && canEdit(entry)) {
                var shortcut:String = (usingPad() ? "[ Y ] " : "[ R ] ") + local("Reset item", "この項目を初期化");
                put(shortcut, 54, 582, 238, fitSize(shortcut, 230, 20, 14), MINT);
            }
        }

        private function confirmationDetails():String {
            if (confirmation.type == "ruleItem") return rules.path + "   " + confirmation.source;
            if (confirmation.type == "reset") return resetSummary();
            if (confirmation.name == "MoveItems") {
                return local("From ", "移動元 ") + confirmedOption("MoveItemsFrom") + " → "
                    + local("To ", "移動先 ") + confirmedOption("MoveItemsTo")
                    + local("    Type ", "    種類 ") + confirmedOption("MoveItemsType");
            }
            if (confirmation.name == "ScrapItems") {
                return local("Source ", "解体元 ") + confirmedOption("ScrapItemsFrom")
                    + local("    Type ", "    種類 ") + confirmedOption("ScrapItemsType");
            }
            return "";
        }

        private function confirmedOption(name:String):String {
            for each (var entry:Object in entries) {
                if (entry.name != name) continue;
                var index:int = int(confirmed[entry.id]);
                return index >= 0 && index < entry.options.length ? String(entry.options[index]) : "—";
            }
            return "—";
        }

        private function drawHelp(description:String, limit:int):void {
            if (!description) return;
            var size:int = 22;
            var lines:Array = helpLines(description, size);
            while (lines.length > limit && size > 14) {
                size -= 2;
                lines = helpLines(description, size);
            }
            if (lines.length > limit) {
                var last:String = lines[limit - 1];
                while (last && measure(last + "…", size, false) > 710) last = last.slice(0, -1);
                lines[limit - 1] = last + "…";
            }
            for (var row:int = 0; row < Math.min(lines.length, limit); row++) {
                put(lines[row], 54, 501 + row * 22, 718, size);
            }
        }

        private function helpLines(description:String, size:int):Array {
            var lines:Array = [];
            for each (var paragraph:String in description.split(/\r?\n/)) {
                while (measure(paragraph, size, false) > 710) {
                    var end:int = paragraph.length - 1;
                    while (end > 1 && measure(paragraph.slice(0, end), size, false) > 710) end--;
                    var word:int = paragraph.lastIndexOf(" ", end);
                    if (!HoloCatalog.JA && word > 0) end = word;
                    while (end > 1 && "、。・）)]ィァェッャュョ".indexOf(paragraph.charAt(end)) >= 0) end--;
                    lines.push(paragraph.slice(0, end));
                    paragraph = paragraph.slice(end).replace(/^ +/, "");
                }
                lines.push(paragraph);
            }
            return lines;
        }

        private function footerButton(index:int, x:int, label:String, hover:Boolean):void {
            var focus:Boolean = selected == index;
            if (focus) rect(chrome, x, CLOSE_Y, FIELD_W, CLOSE_H, MINT);
            choice(x, CLOSE_Y + CLOSE_H / 2, FIELD_W, label, 22,
                focus ? BACKGROUND : MINT, focus ? MINT : PANEL, hover && !focus);
        }

        private function drawInputFooter(back:Boolean):void {
            var hint:String;
            if (history && history.editing) {
                hint = usingPad()
                    ? local("[ A ] Select     [ X ] Show results     [ B ] Cancel",
                        "[ A ] 選択    [ X ] 検索確定    [ B ] 取消")
                    : local("[ F2 ] Mode   [ Shift+Enter ] Select   [ Enter ] Search   [ Tab ] Cancel",
                        "[ F2 ] 入力切替   [ Shift+Enter ] 選択   [ Enter ] 検索確定   [ Tab ] 取消");
            } else if (usingPad()) {
                hint = capturing ? local("[ B ] Cancel", "[ B ] 取消") : back
                    ? local("[ Stick / D-pad ] Select & adjust    [ A ] Confirm    [ B ] Back",
                        "[ 左スティック / 十字キー ] 選択・変更    [ A ] 決定    [ B ] 戻る")
                    : local("[ Stick / D-pad ] Select & adjust    [ A ] Confirm    [ B ] Close",
                        "[ 左スティック / 十字キー ] 選択・変更    [ A ] 決定    [ B ] 閉じる");
            } else {
                hint = capturing ? local("[ Esc ] Cancel", "[ Esc ] 取消") : back
                    ? local("[ ↑↓ ] Select    [ ←→ ] Adjust    [ Enter ] Confirm    [ Tab ] Back",
                        "[ ↑↓ ] 選択    [ ←→ ] 変更    [ Enter ] 決定    [ Tab ] 戻る")
                    : local("[ ↑↓ ] Select    [ ←→ ] Adjust    [ Enter ] Confirm    [ Tab ] Close",
                        "[ ↑↓ ] 選択    [ ←→ ] 変更    [ Enter ] 決定    [ Tab ] 閉じる");
            }
            put(hint, 42, 632, 742, fitSize(hint, 734, 20, 16), MINT, false, "center");
        }

        private function footerAt(x:Number, y:Number):int {
            if (y < CLOSE_Y || y > CLOSE_Y + CLOSE_H) return -1;
            if (x >= FIELD_X && x <= FIELD_X + FIELD_W) return BACK_INDEX;
            if (confirmation) return -1;
            if (((history && history.editing) || showReset()) && x >= MAIN_X && x <= MAIN_X + FIELD_W) return PRIMARY_INDEX;
            return -1;
        }

        private function rowAt(x:Number, y:Number):int {
            var row:int = Math.floor((y - ROW_TOP) / ROW_STEP);
            if (x < 52 || x > 774 || row < 0 || row >= rows.length
                    || y - ROW_TOP - row * ROW_STEP > 49) {
                return -1;
            }
            return row;
        }

        private function sliderValue(entry:Object, x:Number):Number {
            var step:Number = fineHeld() ? entry.fineStep : entry.step;
            var offset:Number = (entry.max - entry.min) * (x - SLIDER_LEFT) / (SLIDER_RIGHT - SLIDER_LEFT);
            return entry.min + Math.round(offset / step) * step;
        }

        private function fineHeld():Boolean {
            return usingPad() ? padButtons[274] && padButtons[275] : (comboMask() & 4) != 0;
        }

        private function modifierLabel():String {
            if (fineHeld()) return selectedEntry.fineStep == selectedEntry.step ? ""
                : (usingPad() ? "LB+RB ×0.1" : "Alt ×0.1");
            if (usingPad()) return padButtons[275] ? "RB ×100" : (padButtons[274] ? "LB ×10" : "");
            if (ctrlHeld()) {
                return "Ctrl ×100";
            }
            if (shiftHeld()) {
                return "Shift ×10";
            }
            return "";
        }

        private function isShift(vk:int):Boolean {
            return vk == 16 || vk == 160 || vk == 161;
        }

        private function isCtrl(vk:int):Boolean {
            return vk == 17 || vk == 162 || vk == 163;
        }

        private function shiftHeld():Boolean {
            return rawShift || rawModifierKeys[16] || rawModifierKeys[160] || rawModifierKeys[161]
                || modifierKeys[16] || modifierKeys[160] || modifierKeys[161];
        }

        private function ctrlHeld():Boolean {
            return rawCtrl || rawModifierKeys[17] || rawModifierKeys[162] || rawModifierKeys[163]
                || modifierKeys[17] || modifierKeys[162] || modifierKeys[163];
        }

        private function positionPointer(x:Number, y:Number):void {
            pointerX = x;
            pointerY = y;
            pointer.x = x;
            pointer.y = y;
            pointer.visible = x >= 0 && x < WIDTH && y >= 0 && y < HEIGHT;
            var row:int = footerAt(x, y);
            if (row < 0) row = rowAt(x, y);
            if (row >= 0 && row < rows.length && rows[row].type == "letters") {
                history.column = letterAt(x, rows[row]);
            }
            if (!dragging && !capturing && row >= 0 && selected != row) {
                changeSelection(row);
            }
        }

        private function samplePointer():void {
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            var x:Number = mouseX;
            var y:Number = mouseY;
            if (!isFinite(x) || !isFinite(y)) {
                return;
            }
            if (isNaN(sampledMouseX) || usingPad()) {
                sampledMouseX = x;
                sampledMouseY = y;
                return;
            }
            if (x == sampledMouseX && y == sampledMouseY) {
                return;
            }
            updatePointer(x, y);
        }

        private function pointerHover():String {
            if (!pointer.visible || usingPad() || capturing || dragging) return "";
            var target:String = clickTarget(pointerX, pointerY);
            // The entire input mode row toggles, but only its arrows highlight.
            return target == "activate" && selectedType("inputMode") ? optionArrowAt(pointerX) : target;
        }

        private function updatePointer(x:Number, y:Number):void {
            sampledMouseX = x;
            sampledMouseY = y;
            var previousRow:int = selected;
            var previousColumn:int = history ? history.column : 0;
            var previousHover:String = pointerHover();
            positionPointer(x, y);
            if (dragging) {
                var value:Number = sliderValue(dragEntry, pointerX);
                if (normalize(dragEntry, value) != displayed[dragEntry.id]) commit(dragEntry, value);
            } else if (previousRow != selected || (history && previousColumn != history.column)
                    || previousHover != pointerHover()) {
                render();
            }
        }

        private function letterAt(x:Number, entry:Object):int {
            return Math.max(0, Math.min(entry.letters.length - 1, Math.floor((x - 56) / 51)));
        }

        private function optionArrowAt(x:Number):String {
            if (x >= OPTION_PREV && x <= OPTION_PREV + OPTION_ARROW_W) return "optionLeft";
            return x >= OPTION_NEXT && x <= OPTION_NEXT + OPTION_ARROW_W ? "optionRight" : "";
        }

        private function clickTarget(x:Number, y:Number):String {
            switch (footerAt(x, y)) {
                case BACK_INDEX: return "back";
                case PRIMARY_INDEX: return "primary";
            }
            var row:int = rowAt(x, y);
            if (capturing || row < 0 || !canEdit(rows[row])) return "";
            switch (rows[row].type) {
                case "hotkey":
                    return x >= FIELD_X && x <= FIELD_X + FIELD_W ? "clear" : "activate";
                case "slider":
                    return x >= SLIDER_LEFT - 12 && x <= SLIDER_RIGHT + 12 ? "slider" : "";
                case "letters":
                    return x >= 56 && x < 56 + rows[row].letters.length * 51 ? "letter" + letterAt(x, rows[row]) : "";
                case "rulePage":
                case "ruleMode":
                case "category":
                case "dropdown":
                    return optionArrowAt(x);
                default:
                    return "activate";
            }
        }

        private function mouseButton(x:Number, y:Number, pressed:Boolean, source:String):void {
            if (pressed) conversion = null;
            if (!isFinite(x) || !isFinite(y)) {
                return;
            }
            var now:int = getTimer();
            if (source != "Accept") {
                lastDirectMouseTime = now;
                commonConfirmAt = -1;
            }
            if (!pressed) {
                delete mouseButtons[source];
                if (mouseWaitRelease) {
                    mouseWaitRelease = false;
                    mouseSource = source;
                    lastClickTime = now;
                    return;
                }
            }
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            if (pressed) {
                if (mouseButtons[source]) {
                    return;
                }
                mouseButtons[source] = true;
                if (mouseWaitRelease || (source == "menu" && now < mouseReadyAt)) {
                    mouseWaitRelease = true;
                    return;
                }
                if (mouseHeld || (source != mouseSource && now - lastClickTime < 160)) {
                    return;
                }
                mouseHeld = true;
                mouseSource = source;
            } else {
                if (!mouseHeld) {
                    return;
                }
                mouseHeld = false;
            }
            lastClickTime = now;
            firstStepDirection = 0;
            positionPointer(x, y);
            var target:String = clickTarget(x, y);
            if (pressed) {
                pressedControl = target;
                pressedRow = selected;
                if (target == "slider") {
                    directionHeld = 0;
                    dragging = true;
                    dragEntry = selectedEntry;
                    commit(dragEntry, sliderValue(dragEntry, x));
                    return;
                }
            } else if (dragging) {
                commit(dragEntry, sliderValue(dragEntry, x));
                endDrag();
                render();
                return;
            } else if (target.length && target == pressedControl && selected == pressedRow) {
                activateTarget(target);
            }
            if (!pressed) {
                pressedControl = "";
            }
            render();
        }

        private function activateTarget(target:String):void {
            if (target.indexOf("letter") == 0) {
                activateSelection();
                return;
            }
            switch (target) {
                case "back": goBack(); break;
                case "primary": activateSelection(); break;
                case "clear": clearBinding(); break;
                case "optionLeft": adjust(-1); break;
                case "optionRight": adjust(1); break;
                case "activate": activateSelection(); break;
            }
        }

        private function endDrag():void {
            if (!dragging) return;
            dragging = false;
            pressedControl = "";
            flushEntry(dragEntry);
            dragEntry = null;
        }

        private function onMouseMove(event:MouseEvent):void {
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt || usingPad()) {
                return;
            }
            if (mouseWaitRelease && !event.buttonDown) {
                mouseWaitRelease = false;
                mouseButtons = {};
            }
            updatePointer(mouseX, mouseY);
        }

        private function onMouseDown(event:MouseEvent):void {
            if (inputPaused || ignoreMouse()) return;
            useDevice(false);
            mouseButton(mouseX, mouseY, true, "Mouse");
        }

        private function onMouseUp(event:MouseEvent):void {
            if (inputPaused || (!mouseHeld && ignoreMouse())) return;
            mouseButton(mouseX, mouseY, false, "Mouse");
        }

        private function onMouseLeave(event:Event):void {
            mouseWaitRelease = mouseWaitRelease || mouseHeld;
            mouseHeld = false;
            pointer.visible = false;
            pressedControl = "";
            commonConfirmAt = -1;
            endDrag();
            render();
        }

        private function onWheel(event:MouseEvent):void {
            if (inputPaused || closing || closeDeadline || closeAfterActionAt || ignoreMouse()
                    || capturing || confirmation || mouseHeld || dragging || !event.delta) return;
            useDevice(false);
            scrollBy(event.delta > 0 ? -1 : 1);
            // Hit-test the new row, including the column under a stationary mouse.
            positionPointer(mouseX, mouseY);
            render();
        }

        private function setCapture(active:Boolean, entryKey:int = 0):void {
            if (capturing == active || !initialized || inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            repeatButton = 0;
            if (!active && captureEntryKey == 276) delete padButtons[276];
            capturing = active;
            soloCandidate = 0;
            multipleMods = false;
            commonConfirmAt = -1;
            directionHeld = 0;
            firstStepDirection = 0;
            if (active) {
                captureStarted = getTimer();
                captureEntryKey = entryKey;
                captureEntryReleased = entryKey == 0;
            }
            render();
        }

        private function captureKeyAllowed(vk:int):Boolean {
            return vk == Keyboard.ESCAPE || (vk > 0 && vk < 256
                && vk != 240 && vk != 242 && HotkeyLabels.valid(vk));
        }

        private function releaseEntryKey(vk:int):void {
            if (capturing && captureEntryKey == vk) captureEntryReleased = true;
            if (confirmationEntryKey == vk) confirmationEntryKey = 0;
        }

        private function comboMask():int {
            return (shiftHeld()?1:0) | (ctrlHeld()?2:0)
                | ((rawAlt || rawModifierKeys[164] || rawModifierKeys[165] || modifierKeys[164] || modifierKeys[165])?4:0);
        }
        private function holdModifier(v:int):void {
            if (!capturing) return;
            if (soloCandidate && soloCandidate != v) multipleMods = true;
            if (!soloCandidate) soloCandidate = v;
            render();
        }
        private function finishModifier(v:int):void {
            if (!capturing || !soloCandidate) return;
            if (multipleMods) {
                if (comboMask()==0) {
                    soloCandidate = 0;
                    multipleMods = false;
                }
                render();
                return;
            }
            if (soloCandidate!=v) return;
            capturedKey = v;
            captureEnded = getTimer();
            setCapture(false);
            commit(selectedEntry, v);
        }
        private function bindingText():String {
            if (!capturing) return displayValue(selectedEntry);
            if (multipleMods) return HotkeyLabels.prefix(comboMask())+"…";
            if (soloCandidate) return HotkeyLabels.label(soloCandidate)+"+…";
            return local("Waiting for input", "入力待ち");
        }
        private function consumeCapture(vk:int):void {
            if (!capturing || usingPad() || !captureKeyAllowed(vk)) {
                return;
            }
            var now:int = getTimer();
            if (vk != Keyboard.ESCAPE && !captureEntryReleased) return;
            if (vk>=160 && vk<=165) {
                holdModifier(vk);
                return;
            }
            if (captureEntryKey == vk && now - captureStarted < 150) {
                return;
            }
            capturedKey = vk;
            captureEnded = now;
            setCapture(false);
            if (vk != Keyboard.ESCAPE) {
                commit(selectedEntry, vk + 512 * comboMask());
            }
        }

        private function clearBinding():void {
            setCapture(false);
            if (selectedType("hotkey")) commit(selectedEntry, 0);
        }

        private function updateRawModifiers(event:KeyboardEvent, vk:int, pressed:Boolean):void {
            var shift:Boolean = isShift(vk);
            var ctrl:Boolean = isCtrl(vk);
            rawShift = shift ? pressed : event.shiftKey;
            rawCtrl = ctrl ? pressed : event.ctrlKey;
            rawAlt = (vk==164 || vk==165) ? pressed : event.altKey;
            if (shift || ctrl || vk==164 || vk==165) {
                rawModifierKeys[vk] = pressed;
            }
            // A menu direction may arrive before the raw arrow key carries its modifiers.
            correctFirstStep();
        }

        private function onKey(event:KeyboardEvent):void {
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            // In pad mode only physical F4SE keyboard events can take over.
            // Scaleform also emits keyboard aliases for controller actions.
            if (usingPad()) return;
            var vk:int = HotkeyLabels.scan(event.keyCode, event.keyLocation);
            if (event.keyCode == Keyboard.ESCAPE) {
                vk = Keyboard.ESCAPE;
            }
            if (!captureKeyAllowed(vk)) {
                event.stopPropagation();
                return;
            }
            useDevice(false);
            updateRawModifiers(event, vk, true);
            handleKeyboard(vk, event.keyCode, event.charCode);
            event.stopPropagation();
        }

        private function handleKeyboard(vk:int, keyCode:int, charCode:uint = 0):void {
            if (keyCode != Keyboard.SPACE) conversion = null;
            var now:int = getTimer();
            // Accept/Jump and the raw key can arrive in either order.
            if (keyCode == Keyboard.ENTER || keyCode == Keyboard.SPACE || keyCode == 69) {
                commonConfirmAt = -1;
                lastKeyboardConfirm = now;
            }
            var repeated:Boolean = pressedKeys[keyCode] !== undefined
                && now - int(pressedKeys[keyCode]) < 900;
            pressedKeys[keyCode] = now;
            if (capturing) {
                if (!repeated) {
                    consumeCapture(vk);
                }
                render();
                return;
            }
            if (vk > 0 && vk == capturedKey && now - captureEnded < 180) {
                return;
            }
            if (isShift(vk) || isCtrl(vk) || vk == 164 || vk == 165) {
                render();
                return;
            }
            if (history && history.editing) {
                var modifiers:int = comboMask();
                if (searchInput.key(keyCode, charCode, (modifiers & 1) != 0, (modifiers & 6) != 0, repeated))
                    return;
                if (keyCode == Keyboard.F2) {
                    if (!repeated) toggleInputMode();
                    return;
                }
                if (keyCode == Keyboard.ENTER) {
                    if (!repeated) {
                        if (shiftHeld()) activateSelection(vk);
                        else finishSearch(true);
                    }
                    return;
                }
                // Leave the caret keys to the text field on the default row.
                if (selectedType("inputMode") && (keyCode == Keyboard.LEFT || keyCode == Keyboard.RIGHT)) return;
            }
            var action:String;
            switch (keyCode) {
                case Keyboard.UP: case 87: action = "up"; break;
                case Keyboard.DOWN: case 83: action = "down"; break;
                case Keyboard.LEFT: case 65: action = "left"; break;
                case Keyboard.RIGHT: case 68: action = "right"; break;
                case Keyboard.ENTER: case Keyboard.SPACE: case 69: action = "confirm"; break;
                case Keyboard.ESCAPE: case Keyboard.TAB: action = "back"; break;
                case Keyboard.PAGE_UP: case Keyboard.PAGE_DOWN:
                    if (!repeated && !confirmation && maxOffset > 0) {
                        pointer.visible = false;
                        scrollBy(keyCode == Keyboard.PAGE_UP ? -VISIBLE_ROWS : VISIBLE_ROWS);
                        render();
                    }
                    return;
                case 82: // R
                    if (!repeated) resetSelected();
                    return;
                case Keyboard.DELETE:
                    if (selectedType("hotkey") && !repeated) {
                        clearBinding();
                    }
                    return;
                default: return;
            }
            if (action == "left" || action == "right") {
                directionInput(action == "left" ? -1 : 1, true, "key" + keyCode, "Key");
            } else if (!(repeated && (action == "confirm" || action == "back"))) {
                commonConfirmAt = -1;
                act(action, "Key", vk);
            }
        }

        private function onKeyUp(event:KeyboardEvent):void {
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            var vk:int = HotkeyLabels.scan(event.keyCode, event.keyLocation);
            if (usingPad() || !captureKeyAllowed(vk)) return;
            if (physicalKey == vk) physicalKey = 0;
            updateRawModifiers(event, vk, false);
            releaseKeyboard(vk,event.keyCode);
        }

        private function releaseKeyboard(vk:int,keyCode:int):void {
            if (history && history.editing) searchInput.release(keyCode);
            if (vk>=160 && vk<=165) finishModifier(vk);
            delete pressedKeys[keyCode];
            releaseEntryKey(vk);
            directionInput(0, false, "key" + keyCode, "Key");
            if (isShift(vk) || isCtrl(vk) || vk == 164 || vk == 165) {
                render();
            }
        }

        private function directionInput(direction:int, pressed:Boolean, source:String, signal:String):void {
            if (!pressed) {
                if (heldDirections[source] == directionHeld) {
                    directionHeld = 0;
                }
                delete heldDirections[source];
                return;
            }
            if (heldDirections[source] || capturing) {
                return;
            }
            heldDirections[source] = direction;
            if (selectedType("slider") && canEdit(selectedEntry)) {
                if (directionHeld == direction) {
                    return;
                }
                directionHeld = direction;
                directionSince = getTimer();
                directionNext = directionSince + 340;
            }
            act(direction < 0 ? "left" : "right", signal);
        }

        private function sliderStep(boost:int = 1):Number {
            var step:Number = selectedEntry.step;
            if (fineHeld()) return selectedEntry.fineStep;
            if (usingPad()) return step * (padButtons[275] ? 100 : padButtons[274] ? 10 : boost);
            if (ctrlHeld()) return step * 100;
            if (shiftHeld()) return step * 10;
            return step * boost;
        }

        private function correctFirstStep():void {
            if (firstStepDirection == 0 || !selectedType("slider") || getTimer() - firstStepAt > 110) {
                return;
            }
            // Keep the short Shift/Ctrl grace period even after a tap. Alt may
            // shrink a held step, but must never change a completed tap.
            var fine:Boolean = fineHeld();
            if (fine && !usingPad() && directionHeld == 0) return;
            var step:Number = sliderStep();
            if (fine || step > firstStepAmount) {
                firstStepAmount = step;
                commit(selectedEntry, firstStepBase + firstStepDirection * step);
                if (fine) firstStepDirection = 0;
            }
        }

        private function adjust(direction:int, boost:int = 1):void {
            var entry:Object = selectedEntry;
            if (!entry) {
                moveFooter(direction);
                return;
            }
            if (!canEdit(entry)) return;
            switch (entry.type) {
                case "inputMode":
                    toggleInputMode();
                    break;
                case "ruleMode":
                    rules.adding = !rules.adding;
                    rules.page = 0;
                    requestRules(0);
                    break;
                case "rulePage":
                    rules.page = (rules.page + direction + rules.pages) % rules.pages;
                    requestRules(2);
                    break;
                case "category":
                    history.cycle(direction);
                    loadRows();
                    break;
                case "letters":
                    history.column = (history.column + direction + entry.letters.length) % entry.letters.length;
                    break;
                case "slider": commit(entry, displayed[entry.id] + direction * sliderStep(boost)); break;
                case "dropdown": commit(entry, displayed[entry.id] + direction); break;
                case "switcher": commit(entry, direction > 0 ? 1 : 0); break;
            }
        }

        private function act(action:String, source:String, vk:int = 0):Boolean {
            if (capturing || inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) return true;
            var now:int = getTimer();
            if ((action == "confirm" || action == "back") && now - captureEnded < 180) return true;
            if (action == lastAction && (source != lastInput || action == "confirm")
                    && now - lastActionTime < 115) return true;
            lastAction = action;
            lastInput = source;
            lastActionTime = now;
            pointer.visible = false;
            switch (action) {
                case "back":
                    goBack();
                    break;
                case "up":
                    if (selected >= VISIBLE_ROWS) changeSelection(rows.length - 1);
                    else if (selected > 0) changeSelection(selected - 1);
                    else scrollBy(-1);
                    break;
                case "down":
                    if (selected < rows.length - 1) changeSelection(selected + 1);
                    else if (selected < VISIBLE_ROWS && !scrollBy(1)) changeSelection(history && history.editing ? PRIMARY_INDEX : BACK_INDEX);
                    break;
                case "left":
                case "right":
                    var direction:int = action == "left" ? -1 : 1;
                    if (selectedType("slider") && canEdit(selectedEntry)) {
                        // Fine is the highest priority, even for whole-number sliders.
                        firstStepDirection = fineHeld() ? 0 : direction;
                        firstStepAt = now;
                        firstStepBase = displayed[selectedEntry.id];
                        firstStepAmount = sliderStep();
                    }
                    adjust(direction);
                    break;
                case "confirm":
                    directionHeld = 0;
                    firstStepDirection = 0;
                    if (closePress < 0 && !dragging) activateSelection(vk);
                    break;
                default:
                    return false;
            }
            render();
            return true;
        }

        private function physicalButton(vk:int, pressed:Boolean):void {
            if (vk >= 266 && vk <= 281) {
                padButton(vk, pressed);
                return;
            }
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt || !captureKeyAllowed(vk)) return;
            if (!pressed && physicalKey == vk) {
                physicalKey = 0;
                releaseKeyboard(vk, vk);
                return;
            }
            if (usingPad()) {
                // Scaleform's keyboard aliases never take over a pad capture.
                if (capturing && captureEntryKey == 276) {
                    if (pressed && vk == Keyboard.ESCAPE) cancelCapture();
                    return;
                }
                var editing:Boolean = history && history.editing;
                if (!pressed || padButtons[276] || (!editing && getTimer() < padGuardUntil)) return;
                if (!capturing && !editing && !(vk == 8 || vk == 9 || vk == 13 || vk == 27 || vk == 32
                        || (vk >= 33 && vk <= 40) || vk == 46 || vk == 65 || vk == 68
                        || vk == 69 || vk == 82 || vk == 83 || vk == 87 || (vk >= 160 && vk <= 165))) return;
                if (capturing && !captureEntryReleased && vk != Keyboard.ESCAPE) return;
                useDevice(false);
                if (!capturing && (vk < 160 || vk > 165)) {
                    physicalKey = vk;
                    handleKeyboard(vk, vk);
                    return;
                }
            }
            var shift:Boolean = isShift(vk);
            var ctrl:Boolean = isCtrl(vk);
            if (shift || ctrl || vk == 164 || vk == 165) {
                modifierKeys[vk] = pressed;
                if (!pressed) {
                    delete rawModifierKeys[vk];
                    if (shift) rawShift = false;
                    else if (ctrl) rawCtrl = false;
                    else rawAlt = false;
                }
                if (pressed) correctFirstStep();
                render();
            }
            if (capturing && pressed) {
                consumeCapture(vk);
                render();
            } else if (!pressed) {
                releaseEntryKey(vk);
                if (vk >= 160 && vk <= 165) finishModifier(vk);
            }
        }

        public function ProcessUserEvent(name:String, pressed:Boolean):Boolean {
            if (resetItems) return true;
            var action:String;
            name = name.toLowerCase();
            // A second Accept after Enter would queue another click on the Search row.
            if (pressed && getTimer() - searchEnded < 180
                    && (name == "accept" || name == "jump" || name == "cancel" || name == "back"))
                return true;
            // W/A/S/D/E and Space also arrive as menu events. In the search editor
            // the raw keyboard event owns them, while the pad keeps its menu events.
            if (history && history.editing && !usingPad() && pressed
                    && (name == "up" || name == "down" || name == "left" || name == "right"
                        || name == "accept" || name == "jump")) return true;
            if (pressed && !inputPaused && !closing && closeDeadline == 0 && !closeAfterActionAt) {
                var vertical:Boolean = name == "up" || name == "down";
                if (vertical || name == "left" || name == "right") {
                    // A deflected stick already owns its repeats, including when
                    // the engine also reports the matching menu direction.
                    if (vertical) commonVertical = true;
                    else commonHorizontal = true;
                    if (stickAction == name && getTimer() - lastStickSample < 200) return true;
                }
            }
            switch (name) {
                case "primaryattack":
                    if (!usingPad()) {
                        mouseButton(mouseX, mouseY, pressed, "menu");
                    }
                    return true;
                case "up": action = "up"; break;
                case "down": action = "down"; break;
                case "left":
                case "right":
                    if (!inputPaused && !closing && closeDeadline == 0 && !closeAfterActionAt
                            && (!pressed || getTimer() - captureEnded >= 180)) {
                        directionInput(name == "left" ? -1 : 1, pressed, name, "menu");
                    }
                    return true;
                case "accept": case "jump": action = "confirm"; break;
                case "cancel": case "back":
                    // After uninstall the quest has stopped and physical events no
                    // longer arrive. Always allow the game to close an unbound tape.
                    if (usingPad() && initialized) return true;
                    action = "back";
                    break;
                default: return false;
            }
            if (!pressed) {
                delete pressedEvents[name];
                if (name == "accept" || name == "jump") {
                    commonEnterReleased = true;
                    if (!initialized && unsynced && closePress >= 0 && usingPad()) padButton(276, false);
                    if (!pressedKeys[Keyboard.ENTER] && physicalKey != Keyboard.ENTER)
                        releaseEntryKey(Keyboard.ENTER);
                }
                return true;
            }
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt || pressedEvents[name]
                    || getTimer() - captureEnded < 180) {
                return true;
            }
            pressedEvents[name] = true;
            if (capturing) {
                if (action == "back") cancelCapture();
                return true;
            }
            if (action == "confirm") {
                if (closePress >= 0) return true;
                var now:int = getTimer();
                // Game Accept has no physical identity or reliable release.
                // Wait for the actual A down/up when navigating with a pad.
                if (usingPad()) {
                    if (!initialized && unsynced && selected == BACK_INDEX) padButton(276, true);
                    return true;
                }
                if (now - lastKeyboardConfirm < 180) return true;
                if (!mouseHeld && !mouseWaitRelease && now - lastClickTime >= 160
                        && (name != "accept" || now - lastDirectMouseTime >= 350)) {
                    commonClick = name == "accept" && pointer.visible;
                    commonClickX = mouseX;
                    commonClickY = mouseY;
                    commonEnterReleased = false;
                    commonConfirmAt = now + 125;
                }
                return true;
            }
            return act(action, "menu");
        }

        private function usingPad():Boolean {
            return padActive;
        }

        private function ignoreMouse():Boolean {
            return usingPad() && (capturing || padButtons[276] || getTimer() < padGuardUntil);
        }

        private function useDevice(pad:Boolean):void {
            deviceKnown = true;
            if (pad) {
                padGuardUntil = getTimer() + 170;
                pointer.visible = false;
                commonConfirmAt = -1;
            }
            if (pad == padActive) return;
            cancelClosePress();
            actionPress = false;
            confirmationEntryKey = 0;
            repeatButton = 0;
            padActive = pad;
            physicalKey = 0;
            directionHeld = 0;
            heldDirections = {};
            firstStepDirection = 0;
            if (pad) {
                endDrag();
                mouseHeld = false;
                pressedControl = "";
                mouseButtons = {};
                pressedKeys = {};
                rawShift = rawCtrl = rawAlt = false;
                rawModifierKeys = {};
                modifierKeys = {};
            } else {
                stickAction = "";
                padButtons = {};
            }
            render();
        }

        private function padButton(code:int, pressed:Boolean):void {
            if (pressed) conversion = null;
            if (inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            if (!pressed && !padButtons[code]) return;
            // The keyboard editor consumes menu directions as possible WASD
            // aliases. Its first physical D-pad press still needs to move.
            var enteringFromSearch:Boolean = history && history.editing && !usingPad();
            useDevice(true);
            var now:int = getTimer();
            if (!pressed) {
                if (repeatButton == code) repeatButton = 0;
                delete padButtons[code];
                if (code == 276 && closePress >= 0) {
                    closeRelease = now;
                    releaseFrame = frameCount;
                    releaseHint = false;
                }
                if (code == 276 && actionPress) {
                    actionPress = false;
                    if (selectedType("execute")) runAction();
                }
                releaseEntryKey(code);
                if (code == 268 || code == 269) {
                    directionInput(code == 268 ? -1 : 1, false, "pad" + code, "pad");
                }
                render();
                return;
            }
            if (padButtons[code]) {
                return;
            }
            padButtons[code] = true;
            commonConfirmAt = -1;
            if (capturing) {
                if (code == 277) {
                    cancelCapture();
                } else if (code == 276 && captureEntryKey != 276
                        && (!captureEntryReleased || now - captureStarted < 400)) {
                    // An alias (Enter, Accept or mouse) arrived before this same physical A.
                    captureEntryKey = 276;
                    captureEntryReleased = false;
                    soloCandidate = 0;
                    multipleMods = false;
                } else if (captureEntryReleased) {
                    capturedKey = code;
                    captureEnded = now;
                    setCapture(false);
                    commit(selectedEntry, code);
                }
                render();
                return;
            }
            // Do not repeat delayed button echoes after the menu action was released.
            if ((code == 266 || code == 267) && now - captureEnded >= 180
                    && (!commonVertical || pressedEvents[code == 266 ? "up" : "down"])) {
                repeatButton = code;
                repeatAt = now + 380;
            }
            // Keep physical codes for capture, hint selection and controllers
            // without a corresponding menu event. Never replay an observed axis.
            if (!enteringFromSearch && (((code == 266 || code == 267) && commonVertical)
                    || ((code == 268 || code == 269) && commonHorizontal))) {
                render();
                return;
            }
            if (now - captureEnded < 180) {
                render();
                return;
            }
            switch (code) {
                case 266: act("up", "pad"); break;
                case 267: act("down", "pad"); break;
                case 268: directionInput(-1, true, "pad" + code, "pad"); break;
                case 269: directionInput(1, true, "pad" + code, "pad"); break;
                case 274: case 275:
                    if (selectedType("slider") && (directionHeld != 0 || stickAction != "")) correctFirstStep();
                    break;
                case 276:
                    if (selectedType("execute") && canEdit(selectedEntry) && confirmationEntryKey == 0
                            && now - confirmationOpened >= 150) {
                        actionPress = true;
                    } else if (selected == BACK_INDEX && !group && !confirmation && !dragging) {
                        closePress = now;
                        closeRelease = -1;
                        releaseHint = false;
                        repeatButton = 0;
                    } else if (!selectedType("execute")) {
                        act("confirm", "pad", code);
                    }
                    break;
                case 277: act("back", "pad"); break;
                case 278:
                    if (history && history.editing) finishSearch(true);
                    else clearBinding();
                    break;
                case 279: resetSelected(); break;
            }
            render();
        }

        public function OnLeftStickInput(x:Number, y:Number, dt:Number = 0.016):void {
            if (!isFinite(x) || !isFinite(y) || inputPaused || closing || closeDeadline > 0 || closeAfterActionAt) {
                return;
            }
            var now:int = getTimer();
            var gap:int = now - lastStickSample;
            var horizontal:Number = Math.abs(x);
            var vertical:Number = Math.abs(y);
            var peak:Number = Math.max(horizontal, vertical);
            lastStickSample = now;
            if (peak >= 0.36) {
                if (!capturing) useDevice(true);
            }
            // A stick can spring slightly past neutral before the async A event
            // reaches us. Keep Close selected until a deliberate upward tilt.
            if (selected == BACK_INDEX && peak < 0.65 && (closePress >= 0 || y < 0)) {
                stickAction = "";
                return;
            }
            if (!initialized && horizontal > vertical && peak >= 0.36) {
                // Ignore adjustment from a stick already deflected while values are blank.
                waitHorizontalRelease = true;
            }
            if (horizontal < 0.21 || (initialized && gap > 200)) waitHorizontalRelease = false;
            if (capturing || peak < 0.21 || (waitHorizontalRelease && horizontal > vertical)) {
                stickAction = "";
                return;
            }

            var action:String = horizontal > vertical
                ? (x < 0 ? "left" : "right") : (y < 0 ? "up" : "down");
            var heldAxis:Number = stickAction == "left" || stickAction == "right"
                ? horizontal : vertical;
            var sameSign:Boolean = (stickAction == "left" && x < 0)
                || (stickAction == "right" && x > 0) || (stickAction == "up" && y < 0)
                || (stickAction == "down" && y > 0);
            if (sameSign && heldAxis >= 0.21 && peak < heldAxis + 0.12) {
                action = stickAction;
            }
            if (action != stickAction || gap > 200) {
                if (peak >= 0.36) {
                    stickAction = action;
                    stickSince = now;
                    stickNext = now + 340;
                    act(action, "pad");
                } else {
                    stickAction = "";
                }
            } else if (gap > 170) {
                stickNext = now + 340;
            } else if (now >= stickNext) {
                if (selectedType("slider") && (action == "right" || action == "left")) {
                    var duration:int = now - stickSince;
                    stickNext = now + (duration >= 2300 ? 60 : duration >= 1100 ? 90 : 130);
                    adjust(action == "right" ? 1 : -1, duration >= 2300 ? 5 : duration >= 1100 ? 2 : 1);
                } else {
                    stickNext = now + 140;
                    act(action, "pad");
                }
            }
        }

        public function onLeftStickInput(x:Number, y:Number, dt:Number = 0.016):void {
            OnLeftStickInput(x, y, dt);
        }

        public function onLeftThumbstickInput(x:Number, y:Number, dt:Number = 0.016):void {
            OnLeftStickInput(x, y, dt);
        }

        public function OnLeftThumbstickInput(x:Number, y:Number, dt:Number = 0.016):void {
            OnLeftStickInput(x, y, dt);
        }

        private function moveFooter(direction:int):void {
            if (direction < 0 && ((history && history.editing) || showReset())) changeSelection(PRIMARY_INDEX);
            if (direction > 0) changeSelection(BACK_INDEX);
        }

        private function changeSelection(row:int):void {
            if (row == selected) return;
            if (utilityProgress && utilityProgress.done) utilityProgress = null;
            if (row >= 0 && row < rows.length && rows[row].type == "letters")
                history.column = Math.min(history.column, rows[row].letters.length - 1);
            if (!unsynced && !resetItems) notice = "";
            cancelClosePress();
            actionPress = false;
            flushEntry(selectedEntry);
            selected = row;
            directionHeld = 0;
            firstStepDirection = 0;
        }

        private function scrollBy(delta:int):Boolean {
            if (confirmation || capturing || dragging || mouseHeld) return false;
            var target:int = Math.max(0, Math.min(maxOffset, scrollOffset + delta));
            if (target == scrollOffset) return false;
            if (!unsynced) notice = "";
            // The slot stays under the cursor, but now refers to a different setting.
            flushEntry(selectedEntry);
            directionHeld = firstStepDirection = 0;
            commonConfirmAt = -1;
            scrollOffset = target;
            loadRows();
            if (selectedType("letters")) history.column = Math.min(history.column, selectedEntry.letters.length - 1);
            return true;
        }

        private function activateSelection(entryKey:int = 0):void {
            if (selected == BACK_INDEX) {
                goBack();
                return;
            }
            if (selected == PRIMARY_INDEX && history && history.editing) {
                finishSearch(true);
                return;
            }
            if (selected == PRIMARY_INDEX && showReset()) {
                openConfirmation({type:"reset", label:resetLabel(), help:resetQuestion()}, entryKey);
                return;
            }
            var entry:Object = selectedEntry;
            if (!entry || !canEdit(entry)) return;
            switch (entry.type) {
                case "rulePath":
                    openRules(entry);
                    break;
                case "ruleItem":
                    openConfirmation({type:"ruleItem", index:entry.index, source:entry.source,
                        label:entry.value + " · " + rules.label, help:entry.label + local(
                            " — Apply to all saves after restarting the game?", "　ゲーム再起動後、全セーブに反映しますか？")}, entryKey);
                    break;
                case "history":
                    openHistory(entry);
                    break;
                case "ruleMode":
                case "rulePage":
                case "category":
                    adjust(1);
                    break;
                case "search":
                    commonConfirmAt = -1;
                    if (rules) {
                        history = new RecentLoot({label:rules.label, categories:[], catalog:true}, local);
                        history.query = rules.query;
                        history.loading = false;
                        history.canConvert = history.readingsRequested = HoloCatalog.JA;
                        historyView++;
                        group = history;
                    }
                    history.edit();
                    resumeSearch(entryKey);
                    showSearch(0);
                    if (HoloCatalog.JA && !history.readingsRequested) {
                        history.readingsRequested = true;
                        this["f4se"].SendExternalEvent("LTMN_ConfigJapanese", ltSession, historyView, 0, "", int(history.skipped));
                    }
                    break;
                case "inputMode":
                    toggleInputMode();
                    break;
                case "erase":
                    changeQuery(history.draft.slice(0, -1), 1);
                    break;
                case "clearSearch":
                    changeQuery("");
                    break;
                case "letters":
                    changeQuery(history.committedDraft + entry.letters[history.column], 3);
                    break;
                case "group":
                    parents.push({group:group, offset:scrollOffset, selected:selected});
                    changeSelection(0);
                    group = entry;
                    scrollOffset = 0;
                    loadRows();
                    break;
                case "switcher":
                    commit(entry, 1 - displayed[entry.id]);
                    break;
                case "hotkey":
                    setCapture(true, entryKey);
                    break;
                case "button":
                    openConfirmation(entry, entryKey);
                    return;
                case "cancel":
                    dismissConfirmation();
                    break;
                case "execute":
                    runAction();
                    break;
            }
            render();
        }

        private function openConfirmation(entry:Object, entryKey:int):void {
            if (hasWrites()) {
                flushWrites();
                if (entry.type != "reset") return;
            }
            notice = "";
            if (utilityProgress && utilityProgress.done) utilityProgress = null;
            confirmation = entry;
            confirmationRow = selected;
            confirmationOpened = getTimer();
            confirmationEntryKey = entryKey;
            changeSelection(0);
            loadRows();
            render();
        }

        private function dismissConfirmation():void {
            confirmation = null;
            confirmationEntryKey = 0;
            actionPress = false;
            changeSelection(confirmationRow);
            loadRows();
        }

        private function runAction():void {
            if (!confirmation || !canEdit(confirmation) || hasWrites() || confirmationEntryKey
                    || getTimer() - confirmationOpened < 150) return;
            if (confirmation.type == "ruleItem") {
                var index:int = confirmation.index;
                dismissConfirmation();
                requestRules(0, index);
                return;
            }
            if (confirmation.type == "reset") {
                resetCategory();
                return;
            }
            var name:String = confirmation.name;
            dismissConfirmation();
            notice = "";
            var now:int = getTimer();
            inFlight = {action:name, since:now, retried:false, request:++nextRequest};
            if (name == "ScrapItems" || name == "MoveItems") {
                utilityProgress = {owner:group, request:nextRequest, start:now, cells:1, done:false, outcome:-1};
            }
            sendWrite();
            render();
        }

        private function flushEntry(entry:Object):void {
            if (entry && entry.hasOwnProperty("id") && pending.hasOwnProperty(entry.id)) {
                pending[entry.id].due = getTimer();
            }
        }

        private function flushWrites():void {
            var now:int = getTimer();
            for each (var entry:Object in pending) entry.due = now;
        }

        private function dispatchPending(now:int):void {
            if (inFlight || !initialized || closing) {
                return;
            }
            if (bindingWrites.length) {
                inFlight = bindingWrites.shift();
                inFlight.since = now;
                inFlight.request = ++nextRequest;
                sendWrite();
                return;
            }
            for (var key:String in pending) {
                var entry:Object = pending[key];
                if (closeDeadline > 0 || entry.due <= now) {
                    inFlight = {index:int(key), value:entry.value, since:now,
                        retried:false, request:++nextRequest};
                    delete pending[key];
                    sendWrite();
                    break;
                }
            }
        }

        private function hasPending(id:int):Boolean {
            if (id < HOTKEY_FIRST) return pending.hasOwnProperty(id);
            for each (var binding:Object in bindingWrites) {
                if (binding.index == id) return true;
            }
            return false;
        }

        private function hasWrites():Boolean {
            if (inFlight || bindingWrites.length) {
                return true;
            }
            for (var key:String in pending) {
                return true;
            }
            return false;
        }

        private function closeTape():void {
            if (!closing && BGSCodeObj && BGSCodeObj.closeHolotape) {
                closing = true;
                conversion = null;
                searchInput.end();
                closeDeadline = 0;
                closeAfterActionAt = 0;
                BGSCodeObj.closeHolotape();
            }
        }

        private function cancelCapture():void {
            if (!capturing) return;
            capturedKey = Keyboard.ESCAPE;
            captureEnded = getTimer();
            setCapture(false);
        }

        private function goBack():void {
            if (closeAfterActionAt) return;
            if (capturing) {
                cancelCapture();
                return;
            }
            endDrag();
            if (confirmation) {
                dismissConfirmation();
            } else if (history && history.editing) {
                finishSearch(false);
            } else if (parents.length) {
                if (rules && rules.request && rules.pending >= 0) return;
                rules = null;
                history = null;
                if (utilityProgress && utilityProgress.done) utilityProgress = null;
                var parentView:Object = parents.pop();
                flushEntry(selectedEntry);
                group = parentView.group;
                scrollOffset = parentView.offset;
                selected = parentView.selected;
                directionHeld = firstStepDirection = 0;
                cancelClosePress();
                loadRows();
            } else {
                requestClose();
            }
            render();
        }

        public function ConfirmQuit():void {
            if (capturing) cancelCapture();
            else if (getTimer() - searchEnded >= 180) act("back", "menu");
        }

        private function requestClose():void {
            if (closeDeadline || closeAfterActionAt) return;
            if (!hasWrites() || unsynced) {
                closeTape();
                return;
            }
            resetInput();
            closeDeadline = getTimer() + 3 * WRITE_WAIT_MS;
            flushWrites();
            render();
        }

        private function cancelClosePress():void {
            closePress = closeRelease = -1;
            releaseHint = false;
        }

        private function resetInput():void {
            cancelClosePress();
            actionPress = false;
            confirmationEntryKey = 0;
            endDrag();
            pressedControl = "";
            pressedRow = -1;
            mouseWaitRelease = mouseWaitRelease || mouseHeld;
            mouseHeld = false;
            mouseSource = "";
            mouseButtons = {};
            mouseReadyAt = getTimer() + 160;
            lastClickTime = -1000;
            lastDirectMouseTime = -1000;
            pointerX = 0;
            pointerY = 0;
            pointer.visible = false;
            sampledMouseX = NaN;
            sampledMouseY = NaN;
            lastAction = "";
            lastInput = "";
            lastActionTime = -1000;
            commonConfirmAt = -1;
            lastKeyboardConfirm = -1000;
            commonClick = false;

            commonClickX = 0;
            commonClickY = 0;
            commonEnterReleased = false;
            pressedKeys = {};
            pressedEvents = {};
            heldDirections = {};
            directionHeld = 0;
            directionSince = 0;
            directionNext = 0;
            firstStepDirection = 0;
            firstStepAt = -1000;
            firstStepBase = 0;
            firstStepAmount = 0;
            rawShift = false;
            rawCtrl = false;
            rawModifierKeys = {};
            modifierKeys = {};
            capturing = false;
            soloCandidate = 0;
            multipleMods = false;
            rawAlt = false;
            captureStarted = 0;
            captureEntryKey = 0;
            captureEntryReleased = false;
            captureEnded = -1000;
            capturedKey = 0;
            searchEnded = -1000;
            physicalKey = 0;
            repeatButton = 0;
            padGuardUntil = -1000;
            padButtons = {};
            stickAction = "";
            lastStickSample = -1000;
            waitHorizontalRelease = false;
            stickNext = 0;
        }

        public function InitProgram():void {
            if (closing) {
                initialized = false;
                ltSession = 0;
                nextRequest = 0;
                confirmed = [];
                displayed = [];
                pending = {};
                bindingWrites = [];
                inFlight = null;
                confirmation = null;
                group = null;
                rules = null;
                history = null;
                utilityProgress = null;
                parents = [];
                scrollOffset = selected = 0;
                resetItems = null;
                status = 0;
                busyUtility = false;
                unsynced = false;
                notice = "";
                deviceKnown = false;
                commonVertical = commonHorizontal = false;
                frameCount = 0;
                loadRows();
            }
            readySince = getTimer();
            closing = false;
            closeDeadline = closeAfterActionAt = 0;
            pausedByGame = false;
            attach(null);
            addEventListener(Event.ENTER_FRAME, tick);
            resetInput();
            resumeSearch();
            render();
        }

        public function SetPlatform(platform:uint, psSwap:Boolean):void {
            if (deviceKnown || initialized) return;
            padActive = platform >= 1 && platform <= 3;
            if (padActive) pointer.visible = false;
            render();
        }

        public function Pause(paused:Boolean):void {
            pausedByGame = paused;
            conversion = null;
            if (paused) searchInput.end();
            else resumeSearch();
            resetInput();
            render();
        }

        public function onCodeObjDestruction():void {
            pausedByGame = true;
            resetInput();
            closing = true;
            detach(null);
            removeEventListener(Event.ENTER_FRAME, tick);
        }
    }
}
