import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../services"

Rectangle {
    id: aiRoot

    radius: Theme.radiusCard
    color: Theme.glassCard
    border.width: 1
    border.color: Theme.glassMutedBorder
    clip: true

    readonly property string aiScript: `${Theme.scriptsDir}/ai-studio.py`

    property int subTab: 0 // 0=Train, 1=Chat
    property string activeModel: "starter"
    property var models: []
    property var ollamaModels: []
    property var dbEntries: []
    property string dbPath: ""
    property string dbSep: "<sep>"
    property int selectedDbIdx: -1
    property var chatHistory: []

    property string trainPrompt: ""
    property string trainResponse: ""
    property string statusMsg: ""
    property string errorMsg: ""
    property bool busy: false

    readonly property var currentModelObj: {
        for (let i = 0; i < models.length; i++) {
            if (models[i].name === activeModel) return models[i];
        }
        return {
            name: activeModel,
            base_engine: "scratch",
            allow_terminal: false,
            sep: "<sep>",
            db_count: 0,
            stats: { good: 0, okay: 0, bad: 0, skip: 0 }
        };
    }

    function runAi(args, onDone) {
        const proc = procComp.createObject(aiRoot, {
            command: ["python3", aiScript].concat(args),
            onFinishedCb: onDone || null
        });
        proc.running = true;
    }

    Component {
        id: procComp
        Process {
            id: p
            property var onFinishedCb: null
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const d = JSON.parse(text);
                        if (p.onFinishedCb) p.onFinishedCb(d);
                    } catch (e) {
                        aiRoot.errorMsg = "Backend error";
                    }
                    p.destroy();
                }
            }
        }
    }

    function refreshAll() {
        runAi(["list-models"], d => {
            if (!d || !d.ok) {
                if (d && d.error) errorMsg = d.error;
                return;
            }
            errorMsg = "";
            models = d.models || [];
            activeModel = d.active_model || (models.length > 0 ? models[0].name : "starter");
            ollamaModels = d.ollama_models || [];
            refreshDb();
            refreshChat();
            loadTrainSample("");
        });
    }

    function refreshDb() {
        runAi(["get-db", activeModel], d => {
            if (d && d.ok) {
                dbEntries = d.entries || [];
                dbPath = d.db_path || "";
                dbSep = d.sep || "<sep>";
                if (selectedDbIdx >= dbEntries.length) selectedDbIdx = -1;
            }
        });
    }

    function refreshChat() {
        runAi(["get-chat", activeModel], d => {
            if (d && d.ok) {
                chatHistory = d.history || [];
                chatList.positionViewAtEnd();
            }
        });
    }

    function loadTrainSample(customPrompt) {
        runAi(["train-sample", activeModel, customPrompt || ""], d => {
            if (d && d.ok) {
                trainPrompt = d.prompt || "";
                trainResponse = d.response || "";
            }
        });
    }

    function rateCurrent(rating) {
        runAi(["rate", activeModel, JSON.stringify({
            prompt: trainPrompt,
            response: trainResponse,
            rating: rating
        })], d => {
            if (d && d.ok) {
                statusMsg = `Rated: ${rating.toUpperCase()}`;
                refreshAll();
            }
        });
    }

    function sendChat() {
        const msg = chatInput.text.trim();
        if (!msg || busy) return;
        chatInput.text = "";
        busy = true;
        errorMsg = "";
        runAi(["chat", activeModel, msg], d => {
            busy = false;
            if (d && d.ok) {
                chatHistory = d.history || [];
                chatList.positionViewAtEnd();
            } else if (d && d.error) {
                errorMsg = d.error;
            }
        });
    }

    Component.onCompleted: refreshAll()

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // Top Bar: [Train] [Chat] Sub-tabs + Model Selector + Create/Copy/Delete
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // [Train] [Chat] Switcher
            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: 164
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: Theme.glassMutedBorder

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 3
                    spacing: 3
                    Repeater {
                        model: [
                            { idx: 0, label: "󰚩 Train" },
                            { idx: 1, label: "󰭹 Chat" }
                        ]
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: aiRoot.subTab === modelData.idx
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            radius: 8
                            color: active ? Theme.primary : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                font.bold: active
                                color: active ? "#0d1117" : Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: aiRoot.subTab = modelData.idx
                            }
                        }
                    }
                }
            }

            // Model Name Input ("name here")
            Rectangle {
                Layout.preferredWidth: 160
                Layout.preferredHeight: 34
                radius: 10
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: modelNameInput.activeFocus ? Theme.primary : Theme.glassMutedBorder

                TextInput {
                    id: modelNameInput
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    color: Theme.fg
                    clip: true
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: "name here"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.fgMuted
                        visible: !modelNameInput.text && !modelNameInput.activeFocus
                    }
                }
            }

            // Make Scratch Model
            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: scratchBtnTxt.implicitWidth + 18
                radius: 10
                color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.18)
                border.width: 1
                border.color: Theme.success
                Text {
                    id: scratchBtnTxt
                    anchors.centerIn: parent
                    text: "+ Scratch Model"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.success
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const nm = modelNameInput.text.trim();
                        if (!nm) { aiRoot.errorMsg = "Enter a model name first"; return; }
                        aiRoot.runAi(["create-scratch", nm], d => {
                            if (d && d.ok) {
                                modelNameInput.text = "";
                                aiRoot.statusMsg = `Created scratch model '${nm}'`;
                                aiRoot.refreshAll();
                            } else if (d && d.error) aiRoot.errorMsg = d.error;
                        });
                    }
                }
            }

            // Copy Model
            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: copyBtnTxt.implicitWidth + 18
                radius: 10
                color: Qt.rgba(Theme.secondary.r, Theme.secondary.g, Theme.secondary.b, 0.18)
                border.width: 1
                border.color: Theme.secondary
                Text {
                    id: copyBtnTxt
                    anchors.centerIn: parent
                    text: "󰆏 Copy Model"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.secondary
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const nm = modelNameInput.text.trim();
                        if (!nm) { aiRoot.errorMsg = "Enter destination name"; return; }
                        aiRoot.runAi(["copy-model", aiRoot.activeModel, nm], d => {
                            if (d && d.ok) {
                                modelNameInput.text = "";
                                aiRoot.statusMsg = `Cloned '${aiRoot.activeModel}' -> '${nm}'`;
                                aiRoot.refreshAll();
                            } else if (d && d.error) aiRoot.errorMsg = d.error;
                        });
                    }
                }
            }

            // Delete Model
            Rectangle {
                Layout.preferredHeight: 34
                Layout.preferredWidth: delBtnTxt.implicitWidth + 18
                radius: 10
                color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.18)
                border.width: 1
                border.color: Theme.danger
                Text {
                    id: delBtnTxt
                    anchors.centerIn: parent
                    text: "󰆴 Delete Model"
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    color: Theme.danger
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        aiRoot.runAi(["delete-model", aiRoot.activeModel], d => {
                            if (d && d.ok) {
                                aiRoot.statusMsg = "Model deleted";
                                aiRoot.refreshAll();
                            } else if (d && d.error) aiRoot.errorMsg = d.error;
                        });
                    }
                }
            }

            Item { Layout.fillWidth: true }

            Text {
                visible: aiRoot.errorMsg.length > 0
                text: aiRoot.errorMsg
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.danger
            }
            Text {
                visible: aiRoot.statusMsg.length > 0 && aiRoot.errorMsg.length === 0
                text: aiRoot.statusMsg
                font.family: Theme.fontFamily
                font.pixelSize: 10
                color: Theme.success
            }
        }

        // Select Model Strip
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "SELECT MODEL:"
                font.family: Theme.fontFamily
                font.pixelSize: 10
                font.bold: true
                color: Theme.fgMuted
            }

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                contentWidth: modelChipsRow.implicitWidth
                clip: true

                RowLayout {
                    id: modelChipsRow
                    spacing: 6
                    Repeater {
                        model: aiRoot.models
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: aiRoot.activeModel === modelData.name
                            Layout.preferredHeight: 28
                            Layout.preferredWidth: chipTxt.implicitWidth + 18
                            radius: 8
                            color: active ? Theme.primary : Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: active ? Theme.primary : Theme.glassMutedBorder
                            Text {
                                id: chipTxt
                                anchors.centerIn: parent
                                text: `${modelData.name} (${modelData.db_count})`
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: active
                                color: active ? "#0d1117" : Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    aiRoot.runAi(["select-model", modelData.name], d => {
                                        if (d && d.ok) aiRoot.refreshAll();
                                    });
                                }
                            }
                        }
                    }
                }
            }
        }

        // ======================== SUB-TAB 0: TRAIN ========================
        RowLayout {
            visible: aiRoot.subTab === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // Left: Rating & Permissions & Engine
            Rectangle {
                Layout.preferredWidth: 460
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.03)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: "TRAIN & EVALUATE"
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fgMuted
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            readonly property var st: aiRoot.currentModelObj.stats || ({})
                            text: `G:${st.good||0}  O:${st.okay||0}  B:${st.bad||0}  S:${st.skip||0}`
                            font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.secondary
                        }
                    }

                    // Test Prompt Input
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 32
                            radius: 8
                            color: Qt.rgba(1, 1, 1, 0.06)
                            border.width: 1
                            border.color: Theme.glassMutedBorder
                            TextInput {
                                id: testPromptInput
                                anchors.fill: parent
                                anchors.margins: 8
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fg; clip: true
                                text: aiRoot.trainPrompt
                                onAccepted: aiRoot.loadTrainSample(text)
                                Text {
                                    anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                    text: "Test prompt..."
                                    font.family: Theme.fontFamily; font.pixelSize: 11; color: Theme.fgMuted
                                    visible: !testPromptInput.text && !testPromptInput.activeFocus
                                }
                            }
                        }
                        Rectangle {
                            Layout.preferredHeight: 32; Layout.preferredWidth: 64; radius: 8
                            color: Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.22)
                            Text {
                                anchors.centerIn: parent; text: "Test"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.primary
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: aiRoot.loadTrainSample(testPromptInput.text)
                            }
                        }
                        Rectangle {
                            Layout.preferredHeight: 32; Layout.preferredWidth: 64; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                anchors.centerIn: parent; text: "Sample"
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: aiRoot.loadTrainSample("")
                            }
                        }
                    }

                    // Model Output Preview
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 10
                        color: Qt.rgba(0, 0, 0, 0.28)
                        border.width: 1
                        border.color: Theme.glassMutedBorder

                        ScrollView {
                            anchors.fill: parent
                            anchors.margins: 10
                            clip: true
                            TextEdit {
                                width: parent.width
                                wrapMode: TextEdit.Wrap
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.fg
                                text: aiRoot.trainResponse
                                onTextChanged: aiRoot.trainResponse = text
                            }
                        }
                    }

                    // Good / Okay / Bad / Skip Buttons
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [
                                { id: "good", label: "󰔓 Good", col: Theme.success },
                                { id: "okay", label: "󰗠 Okay", col: Theme.warning },
                                { id: "bad", label: "󰔑 Bad", col: Theme.danger },
                                { id: "skip", label: "󰒭 Skip", col: Theme.fgMuted }
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 34
                                radius: 9
                                color: Qt.rgba(modelData.col.r, modelData.col.g, modelData.col.b, 0.20)
                                border.width: 1
                                border.color: modelData.col
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.label
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: modelData.col
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: aiRoot.rateCurrent(modelData.id)
                                }
                            }
                        }
                    }

                    // Terminal Access & Engine Config
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 74
                        radius: 10
                        color: Qt.rgba(1, 1, 1, 0.04)
                        border.width: 1
                        border.color: aiRoot.currentModelObj.allow_terminal ? Theme.warning : Theme.glassMutedBorder

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                Text {
                                    text: aiRoot.currentModelObj.allow_terminal
                                        ? "󰆍 Terminal Access: ALLOWED"
                                        : "󰆍 Terminal Access: BLOCKED"
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: aiRoot.currentModelObj.allow_terminal ? Theme.warning : Theme.fgMuted
                                }
                                Item { Layout.fillWidth: true }
                                Rectangle {
                                    Layout.preferredWidth: 74; Layout.preferredHeight: 24; radius: 12
                                    color: aiRoot.currentModelObj.allow_terminal ? Theme.warning : Qt.rgba(1, 1, 1, 0.10)
                                    Text {
                                        anchors.centerIn: parent
                                        text: aiRoot.currentModelObj.allow_terminal ? "Allow: ON" : "Allow: OFF"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; font.bold: true
                                        color: aiRoot.currentModelObj.allow_terminal ? "#0d1117" : Theme.fg
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const next = !aiRoot.currentModelObj.allow_terminal;
                                            aiRoot.runAi(["set-config", aiRoot.activeModel, JSON.stringify({ allow_terminal: next })], () => aiRoot.refreshAll());
                                        }
                                    }
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6
                                Text {
                                    text: `Engine: ${aiRoot.currentModelObj.base_engine || "scratch"}  •  Sep: ${aiRoot.dbSep}`
                                    font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fgMuted
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                                Rectangle {
                                    visible: aiRoot.ollamaModels.length > 0
                                    Layout.preferredHeight: 22; Layout.preferredWidth: engTxt.implicitWidth + 12; radius: 6
                                    color: Qt.rgba(Theme.tertiary.r, Theme.tertiary.g, Theme.tertiary.b, 0.18)
                                    Text {
                                        id: engTxt
                                        anchors.centerIn: parent
                                        text: "Cycle Ollama/Scratch"
                                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.tertiary
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            const opts = ["scratch"].concat(aiRoot.ollamaModels.map(m => "ollama:" + m));
                                            const cur = aiRoot.currentModelObj.base_engine || "scratch";
                                            const next = opts[(opts.indexOf(cur) + 1) % opts.length];
                                            aiRoot.runAi(["set-config", aiRoot.activeModel, JSON.stringify({ base_engine: next })], () => aiRoot.refreshAll());
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Right: Database Editor (<sep> file)
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(1, 1, 1, 0.03)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: `DATABASE (${aiRoot.dbEntries.length})  •  separator: ${aiRoot.dbSep}`
                            font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.fgMuted
                        }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            Layout.preferredHeight: 24; Layout.preferredWidth: openDbTxt.implicitWidth + 12; radius: 6
                            color: Qt.rgba(1, 1, 1, 0.08)
                            Text {
                                id: openDbTxt; anchors.centerIn: parent; text: "󰈙 Open File"
                                font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (aiRoot.dbPath) Quickshell.execDetached(["xdg-open", aiRoot.dbPath]);
                                }
                            }
                        }
                    }

                    // Add to Database Inputs
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 30; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Theme.glassMutedBorder
                            TextInput {
                                id: dbPromptIn
                                anchors.fill: parent; anchors.margins: 7
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; clip: true
                                Text {
                                    anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                    text: "Prompt..."
                                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                                    visible: !dbPromptIn.text && !dbPromptIn.activeFocus
                                }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 30; radius: 8
                            color: Qt.rgba(1, 1, 1, 0.06); border.width: 1; border.color: Theme.glassMutedBorder
                            TextInput {
                                id: dbRespIn
                                anchors.fill: parent; anchors.margins: 7
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg; clip: true
                                Text {
                                    anchors.fill: parent; verticalAlignment: Text.AlignVCenter
                                    text: "Response..."
                                    font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fgMuted
                                    visible: !dbRespIn.text && !dbRespIn.activeFocus
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 30; radius: 8
                            color: Qt.rgba(Theme.success.r, Theme.success.g, Theme.success.b, 0.20)
                            border.width: 1; border.color: Theme.success
                            Text {
                                anchors.centerIn: parent; text: "+ Add to Database"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true; color: Theme.success
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const p = dbPromptIn.text.trim();
                                    const r = dbRespIn.text.trim();
                                    if (!p || !r) { aiRoot.errorMsg = "Enter prompt and response"; return; }
                                    aiRoot.runAi(["add-db", aiRoot.activeModel, JSON.stringify({ prompt: p, response: r })], d => {
                                        if (d && d.ok) {
                                            dbPromptIn.text = "";
                                            dbRespIn.text = "";
                                            aiRoot.statusMsg = "Added to database";
                                            aiRoot.refreshAll();
                                        }
                                    });
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true; Layout.preferredHeight: 30; radius: 8
                            color: aiRoot.selectedDbIdx >= 0
                                ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22)
                                : Qt.rgba(1, 1, 1, 0.05)
                            border.width: 1
                            border.color: aiRoot.selectedDbIdx >= 0 ? Theme.danger : Theme.glassMutedBorder
                            Text {
                                anchors.centerIn: parent; text: "- Remove from Database"
                                font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                color: aiRoot.selectedDbIdx >= 0 ? Theme.danger : Theme.fgMuted
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                enabled: aiRoot.selectedDbIdx >= 0
                                onClicked: {
                                    aiRoot.runAi(["remove-db", aiRoot.activeModel, String(aiRoot.selectedDbIdx)], d => {
                                        if (d && d.ok) {
                                            aiRoot.selectedDbIdx = -1;
                                            aiRoot.statusMsg = "Removed entry";
                                            aiRoot.refreshAll();
                                        }
                                    });
                                }
                            }
                        }
                    }

                    // Database Entries List
                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 5
                        model: aiRoot.dbEntries

                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            readonly property bool selected: aiRoot.selectedDbIdx === index
                            width: ListView.view.width
                            height: 46
                            radius: 8
                            color: selected
                                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.20)
                                : Qt.rgba(1, 1, 1, 0.04)
                            border.width: 1
                            border.color: selected ? Theme.primary : Theme.glassMutedBorder

                            RowLayout {
                                anchors.fill: parent; anchors.margins: 8; spacing: 6
                                ColumnLayout {
                                    Layout.fillWidth: true; spacing: 1
                                    Text {
                                        text: `${modelData.prompt}  ${aiRoot.dbSep}  ${modelData.response}`
                                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                                        elide: Text.ElideRight; Layout.fillWidth: true
                                    }
                                    Text {
                                        text: `weight: ${modelData.weight}  •  ${modelData.source}`
                                        font.family: Theme.fontFamily; font.pixelSize: 8; color: Theme.fgMuted
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: aiRoot.selectedDbIdx = (aiRoot.selectedDbIdx === index ? -1 : index)
                            }
                        }
                    }
                }
            }
        }

        // ======================== SUB-TAB 1: CHAT ========================
        ColumnLayout {
            visible: aiRoot.subTab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            // Status Banner
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Text {
                    text: `Chatting with '${aiRoot.activeModel}'  •  Terminal: ${aiRoot.currentModelObj.allow_terminal ? "ALLOWED (use 'run <cmd>' or ask)" : "OFF"}`
                    font.family: Theme.fontFamily; font.pixelSize: 10
                    color: aiRoot.currentModelObj.allow_terminal ? Theme.warning : Theme.fgMuted
                }
                Item { Layout.fillWidth: true }
                Rectangle {
                    Layout.preferredHeight: 24; Layout.preferredWidth: clrTxt.implicitWidth + 14; radius: 6
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Text {
                        id: clrTxt; anchors.centerIn: parent; text: "Clear Chat"
                        font.family: Theme.fontFamily; font.pixelSize: 9; color: Theme.fg
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: aiRoot.runAi(["clear-chat", aiRoot.activeModel], () => aiRoot.refreshChat())
                    }
                }
            }

            // Messages List
            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 14
                color: Qt.rgba(0, 0, 0, 0.25)
                border.width: 1
                border.color: Theme.glassMutedBorder

                ListView {
                    id: chatList
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    spacing: 8
                    model: aiRoot.chatHistory

                    delegate: ColumnLayout {
                        required property var modelData
                        readonly property bool isUser: modelData.role === "user"
                        width: ListView.view.width
                        spacing: 4

                        Rectangle {
                            Layout.alignment: isUser ? Qt.AlignRight : Qt.AlignLeft
                            Layout.maximumWidth: ListView.view.width * 0.78
                            implicitWidth: Math.min(ListView.view.width * 0.78, msgTxt.implicitWidth + 22)
                            implicitHeight: msgTxt.implicitHeight + 16
                            radius: 12
                            color: isUser
                                ? Qt.rgba(Theme.primary.r, Theme.primary.g, Theme.primary.b, 0.25)
                                : Qt.rgba(1, 1, 1, 0.07)
                            border.width: 1
                            border.color: isUser ? Theme.primary : Theme.glassMutedBorder

                            Text {
                                id: msgTxt
                                anchors.fill: parent
                                anchors.margins: 9
                                text: modelData.text || ""
                                wrapMode: Text.Wrap
                                font.family: Theme.fontFamily
                                font.pixelSize: 11
                                color: Theme.fg
                            }
                        }

                        // Terminal Execution Output Cards
                        Repeater {
                            model: modelData.terminal_runs || []
                            delegate: Rectangle {
                                required property var modelData
                                Layout.alignment: Qt.AlignLeft
                                Layout.preferredWidth: ListView.view.width * 0.82
                                implicitHeight: termCol.implicitHeight + 14
                                radius: 10
                                color: "#0a0e14"
                                border.width: 1
                                border.color: modelData.exit_code === 0 ? Theme.success : Theme.danger

                                ColumnLayout {
                                    id: termCol
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 4
                                    Text {
                                        text: `$ ${modelData.command}  [exit ${modelData.exit_code}]`
                                        font.family: Theme.fontFamily; font.pixelSize: 10; font.bold: true
                                        color: modelData.exit_code === 0 ? Theme.success : Theme.danger
                                        Layout.fillWidth: true; wrapMode: Text.Wrap
                                    }
                                    Text {
                                        visible: (modelData.stdout || "").length > 0
                                        text: modelData.stdout || ""
                                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.fg
                                        Layout.fillWidth: true; wrapMode: Text.Wrap
                                    }
                                    Text {
                                        visible: (modelData.stderr || "").length > 0
                                        text: modelData.stderr || ""
                                        font.family: Theme.fontFamily; font.pixelSize: 10; color: Theme.danger
                                        Layout.fillWidth: true; wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Chat Input Bar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 38
                    radius: 10
                    color: Qt.rgba(1, 1, 1, 0.06)
                    border.width: 1
                    border.color: chatInput.activeFocus ? Theme.primary : Theme.glassMutedBorder

                    TextInput {
                        id: chatInput
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        verticalAlignment: TextInput.AlignVCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        color: Theme.fg
                        clip: true
                        onAccepted: aiRoot.sendChat()
                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: aiRoot.busy ? "Thinking..." : "Message AI... (e.g. 'run ls -la' when terminal allowed)"
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            color: Theme.fgMuted
                            visible: !chatInput.text && !chatInput.activeFocus
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 88
                    Layout.preferredHeight: 38
                    radius: 10
                    color: aiRoot.busy ? Qt.rgba(1, 1, 1, 0.08) : Theme.primary
                    Text {
                        anchors.centerIn: parent
                        text: aiRoot.busy ? "..." : "Send 󰒊"
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        color: aiRoot.busy ? Theme.fgMuted : "#0d1117"
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: aiRoot.sendChat()
                    }
                }
            }
        }
    }
}
