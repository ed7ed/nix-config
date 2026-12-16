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

        readonly property color borderTint:
            backend.uiState === "loading"   ? Local.Theme.pending
          : backend.uiState === "unchanged" ? Local.Theme.saved
          : backend.uiState === "error"     ? Local.Theme.error
          :                                   Local.Theme.accent

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore

        WlrLayershell.namespace: "wm-spellcheck-osd"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus:
            (backend.closing || backend.committing) ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive

        Component.onCompleted: {
            panel.shown = true;
            if (backend.hasInitialText) {
                card.forceActiveFocus();
                backend.runQuery("", "", "");
            } else {
                Qt.callLater(function() { textInputEditor.activate(""); });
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
            if (act === "apply") backend.stage("apply");
            else if (act === "copy") backend.stage("copy");
            else if (act === "speak") backend.speak();
            else if (act === "translate") backend.toggleTranslate();
            else if (act === "diff") backend.toggleDiffMode();
            else if (act === "edit") backend.startEditing();
            else if (act === "retry") backend.runQuery("", backend.currentPrompt, "");
            else if (act === "check") textInputEditor.submitCurrent();
            else if (act === "input-translate") textInputEditor.submitTranslate();
            else if (act === "newline") textInputEditor.insertNewline();
            else if (act === "quit") backend.quit();
        }

        Local.Backend {
            id: backend
            onFocusCard: card.forceActiveFocus()
            onFocusPromptEditor: function(prompt) { promptEditor.activate(prompt); }
            onResetDiffScroll: diffView.resetScroll()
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

            opacity: (backend.closing || backend.committing) ? 0.0 : (panel.shown ? 1.0 : 0.0)
            scale: (backend.closing || backend.committing) ? 0.95 : (panel.shown ? 1.0 : 0.93)
            transform: Translate {
                y: (backend.closing || backend.committing) ? 10 : (panel.shown ? 0 : 12)
                Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            }

            Behavior on width { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on radius { NumberAnimation { duration: 210; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
            Behavior on border.color { ColorAnimation { duration: 180 } }

            MouseArea {
                anchors.fill: parent
            }

            focus: !backend.isTextFocused

            Keys.onPressed: function(event) {
                if (backend.isTextFocused) return;

                if (event.key === Qt.Key_Escape || panel.matchesKey(event, Qt.Key_Q, 24, "й")) {
                    event.accepted = true;
                    backend.quit();
                    return;
                }

                const canActOnResult = backend.uiState === "preview" || backend.uiState === "unchanged";
                if (canActOnResult && backend.canSpeak && panel.matchesKey(event, Qt.Key_S, 39, "і")) {
                    event.accepted = true;
                    backend.speak();
                    return;
                }
                if (canActOnResult && backend.canTranslate && panel.matchesKey(event, Qt.Key_T, 28, "е")) {
                    event.accepted = true;
                    backend.toggleTranslate();
                    return;
                }

                if (backend.uiState === "preview") {
                    const isEnter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
                    if (isEnter || panel.matchesKey(event, Qt.Key_A, 38, "ф")) {
                        event.accepted = true;
                        backend.stage("apply");
                        return;
                    }
                    if (panel.matchesKey(event, Qt.Key_Y, 29, "н")) {
                        event.accepted = true;
                        backend.stage("copy");
                        return;
                    }
                    if (panel.matchesKey(event, Qt.Key_D, 40, "в")) {
                        event.accepted = true;
                        backend.toggleDiffMode();
                        return;
                    }
                }

                if (backend.hasPreviewRows) {
                    if (event.key === Qt.Key_Down || panel.matchesKey(event, Qt.Key_J, 44, "о")) {
                        event.accepted = true;
                        diffView.scrollBy(28);
                        return;
                    }
                    if (event.key === Qt.Key_Up || panel.matchesKey(event, Qt.Key_K, 45, "л")) {
                        event.accepted = true;
                        diffView.scrollBy(-28);
                        return;
                    }
                    if (event.key === Qt.Key_PageDown || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D)) {
                        event.accepted = true;
                        diffView.pageBy(0.6);
                        return;
                    }
                    if (event.key === Qt.Key_PageUp || ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_U)) {
                        event.accepted = true;
                        diffView.pageBy(-0.6);
                        return;
                    }
                }

                if (backend.uiState !== "loading" && panel.matchesKey(event, Qt.Key_E, 26, "у")) {
                    event.accepted = true;
                    backend.startEditing();
                    return;
                }

                if (backend.uiState === "error" && panel.matchesKey(event, Qt.Key_R, 27, "к")) {
                    event.accepted = true;
                    backend.runQuery("", backend.currentPrompt, "");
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
                    showHeader: false
                    allowTranslateShortcut: backend.canTranslate
                    placeholderText: "Type or paste text to check..."
                    minBoxHeight: 88
                    maxBoxHeight: 240
                    width: parent.width
                    onSubmitted: function(enteredText) { backend.runQuery("", "", enteredText); }
                    onTranslateSubmitted: function(enteredText) { backend.runQuery("translate", "", enteredText); }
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
                    showHeader: true
                    headerText: "Edit prompt to ai"
                    submitRestLabel: " run"
                    cancelRestLabel: " back"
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
