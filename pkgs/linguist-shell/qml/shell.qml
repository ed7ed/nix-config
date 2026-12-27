// Layer-shell overlay composition root wiring backend state, keyboard shortcuts, and views.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "." as Local

ShellRoot {
    PanelWindow {
        id: panel

        property bool shown: false
        readonly property bool hidden: backend.closing || backend.committing

        readonly property color borderTint:
            (backend.uiState === "loading" || backend.isBuffering) ? Local.Theme.pending
          : backend.uiState === "unchanged" ? Local.Theme.saved
          : backend.uiState === "error"     ? Local.Theme.error
          :                                   Local.Theme.accent

        anchors { top: true; bottom: true; left: true; right: true }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore

        WlrLayershell.namespace: "linguist-shell-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: hidden ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        Component.onCompleted: {
            panel.shown = true;
            if (backend.isInputting) {
                Qt.callLater(function() { textInputEditor.activate(backend.sourceText); });
            } else {
                card.forceActiveFocus();
                if (backend.initialMode === "speak") backend.openSpeak(backend.sourceText);
                else backend.runQuery("", "", "");
            }
        }

        function matchesKey(event, qtKey, scanCode, uaChar) {
            if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) {
                return false;
            }
            return event.key === qtKey
                || event.nativeScanCode === scanCode
                || event.text.toLowerCase() === uaChar;
        }

        function dispatchAction(act) {
            const handlers = {
                "apply":           function() { backend.stage("apply"); },
                "copy":            function() { backend.stage("copy"); },
                "speak":           backend.speak,
                "translate":       backend.toggleTranslate,
                "diff":            backend.toggleDiffMode,
                "edit":            backend.startEditing,
                "reset":           backend.reset,
                "retry":           function() { backend.runQuery("", "", ""); },
                "check":           textInputEditor.submitCurrent,
                "input-translate": textInputEditor.submitTranslate,
                "input-speak":     textInputEditor.submitSpeak,
                "newline":         textInputEditor.insertNewline,
                "quit":            backend.quit
            };
            handlers[act]();
        }

        function handleKey(event) {
            if (event.key === Qt.Key_Escape || matchesKey(event, Qt.Key_Q, 24, "й")) {
                backend.quit();
                return true;
            }

            const state = backend.uiState;
            const canAct = state === "preview" || state === "unchanged" || state === "speak";
            if (canAct && backend.canSpeak && matchesKey(event, Qt.Key_S, 39, "і")) {
                backend.speak();
                return true;
            }
            if (canAct && backend.canTranslate && matchesKey(event, Qt.Key_T, 28, "е")) {
                backend.toggleTranslate();
                return true;
            }
            if (canAct && backend.canReset && matchesKey(event, Qt.Key_R, 27, "к")) {
                backend.reset();
                return true;
            }

            if (state === "preview") {
                const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                if (isEnter || matchesKey(event, Qt.Key_A, 38, "ф")) { backend.stage("apply"); return true; }
                if (matchesKey(event, Qt.Key_Y, 29, "н")) { backend.stage("copy"); return true; }
                if (backend.isCheck && matchesKey(event, Qt.Key_D, 40, "в")) { backend.toggleDiffMode(); return true; }
            }

            if (backend.hasPreviewRows) {
                const ctrl = event.modifiers & Qt.ControlModifier;
                if (event.key === Qt.Key_Down || matchesKey(event, Qt.Key_J, 44, "о")) { diffView.scrollBy(28); return true; }
                if (event.key === Qt.Key_Up || matchesKey(event, Qt.Key_K, 45, "л")) { diffView.scrollBy(-28); return true; }
                if (event.key === Qt.Key_PageDown || (ctrl && event.key === Qt.Key_D)) { diffView.pageBy(0.6); return true; }
                if (event.key === Qt.Key_PageUp || (ctrl && event.key === Qt.Key_U)) { diffView.pageBy(-0.6); return true; }
            }

            if (state !== "loading" && backend.isCheck && matchesKey(event, Qt.Key_E, 26, "у")) {
                backend.startEditing();
                return true;
            }
            if (state === "error" && matchesKey(event, Qt.Key_R, 27, "к")) {
                backend.runQuery("", "", "");
                return true;
            }
            return false;
        }

        Local.Backend {
            id: backend
            onFocusCard: card.forceActiveFocus()
            onFocusPromptEditor: function(prompt) { promptEditor.activate(prompt); }
            onFocusTextInput: textInputEditor.activate("")
            onResetDiffScroll: diffView.resetScroll()
            onEnsureDiffRowVisible: function(rowIndex) { diffView.ensureRowVisible(rowIndex); }
        }

        Rectangle {
            anchors.fill: parent
            color: Local.Theme.scrim
            visible: Local.Theme.dimBackground
            opacity: panel.hidden ? 0.0 : (panel.shown ? 1.0 : 0.0)
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            onClicked: backend.quit()
        }

        Rectangle {
            id: card
            anchors.centerIn: parent

            readonly property real maxCardWidth: Math.min(
                Local.Theme.widgetWidth,
                Math.max(Local.Theme.widgetMinWidth, panel.width - 80)
            )
            width: backend.isCompact ? (statusPill.implicitWidth + 32) : maxCardWidth
            height: backend.isCompact
                ? Local.Theme.pillHeight
                : (cardContent.implicitHeight + Local.Theme.cardPadding * 2)
            radius: backend.isCompact ? (Local.Theme.pillHeight / 2) : Local.Theme.cardRadius

            color: Local.Theme.background
            border.width: Local.Theme.borderWidth
            border.color: Qt.rgba(panel.borderTint.r, panel.borderTint.g, panel.borderTint.b, 0.78)

            opacity: panel.hidden ? 0.0 : (panel.shown ? 1.0 : 0.0)
            scale: panel.hidden ? 0.95 : (panel.shown ? 1.0 : 0.93)
            transform: Translate {
                y: panel.hidden ? 10 : (panel.shown ? 0 : 12)
                Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }

            Behavior on width { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 180 } }

            MouseArea { anchors.fill: parent }

            focus: !backend.isTextFocused
            Keys.onPressed: function(event) {
                if (!backend.isTextFocused && panel.handleKey(event)) {
                    event.accepted = true;
                }
            }

            Local.StatusPill {
                id: statusPill
                visible: backend.isCompact
                anchors.centerIn: parent
                backend: backend
                onActionRequested: function(act) { panel.dispatchAction(act); }
            }

            Column {
                id: cardContent
                visible: !backend.isCompact
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: Local.Theme.cardPadding
                }
                spacing: 10

                Local.CardHeader {
                    width: parent.width
                    backend: backend
                    onActionTriggered: function(act) { panel.dispatchAction(act); }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Local.Theme.border
                }

                Local.TextBoxEditor {
                    id: textInputEditor
                    visible: backend.isInputting
                    allowTranslateShortcut: backend.canTranslate && backend.initialMode !== "translate"
                    allowSpeakShortcut: backend.canSpeakInput
                    highlightRange: backend.isInputting && backend.isSpeaking && backend.canSpeakInput ? backend.highlightRange : null
                    placeholderText: "Type or paste text..."
                    minBoxHeight: 88
                    maxBoxHeight: 240
                    width: parent.width
                    onSubmitted: function(enteredText) {
                        if (backend.initialMode === "speak") backend.openSpeak(enteredText);
                        else backend.runQuery("", "", enteredText);
                    }
                    onTranslateSubmitted: function(enteredText) { backend.runQuery("translate", "", enteredText); }
                    onSpeakSubmitted: function(enteredText) { backend.speakInput(enteredText); }
                    onCancelled: backend.quit()
                }

                Local.DiffView {
                    id: diffView
                    visible: backend.hasPreviewRows && !backend.isInputting
                    width: parent.width
                    maxViewHeight: backend.isEditing
                        ? Math.min(220, Local.Theme.widgetMaxHeight)
                        : Math.min(Local.Theme.widgetMaxHeight, Math.max(160, panel.height - 200))
                    rows: backend.diffRows
                }

                Rectangle {
                    visible: backend.isEditing && backend.hasPreviewRows
                    width: parent.width
                    height: 1
                    color: Local.Theme.border
                }

                Local.TextBoxEditor {
                    id: promptEditor
                    visible: backend.isEditing
                    headerText: "Edit prompt to ai"
                    minBoxHeight: 50
                    maxBoxHeight: 130
                    width: parent.width
                    onSubmitted: function(newPrompt) { backend.runQuery("", newPrompt.trim(), ""); }
                    onCancelled: backend.cancelEditing()
                }
            }
        }
    }
}
