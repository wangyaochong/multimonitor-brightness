import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    property var monitors: []
    property var monitorLayout: ({ x: 0, y: 0, width: 1, height: 1 })
    property string activeMonitor: ""
    property bool loading: true
    property string helperDir: "/home/wyc/.local/share/plasma/plasmoids/org.kde.plasma.multimonitor-brightness/contents/helper"

    switchWidth: Kirigami.Units.gridUnit * 10
    switchHeight: Kirigami.Units.gridUnit * 10
    toolTipMainText: Plasmoid.title
    toolTipSubText: monitors.length + " monitors"

    Plasmoid.icon: "video-display-brightness"
    Plasmoid.title: i18n("Multi-Monitor Brightness")
    Plasmoid.status: PlasmaCore.Types.ActiveStatus

    function refreshMonitors() {
        root.loading = true;
        var cmd = "python3 " + helperDir + "/monitor_detect.py";
        detectSource.connectedSources = detectSource.connectedSources.concat(cmd);
    }

    Timer {
        id: highlightClearTimer
        interval: 600
        onTriggered: root.activeMonitor = ""
    }

    compactRepresentation: PC3.ToolButton {
        icon.name: "video-display-brightness"
        display: QQC2.AbstractButton.IconOnly
        onClicked: root.expanded = !root.expanded

        PC3.ToolTip.text: root.toolTipMainText + "\n" + root.toolTipSubText
        PC3.ToolTip.visible: hovered
        PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    fullRepresentation: ColumnLayout {
        id: fullRep
        Layout.minimumWidth: Kirigami.Units.gridUnit * 22
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        Layout.preferredWidth: Kirigami.Units.gridUnit * 28

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.smallSpacing

            PC3.Label {
                text: Plasmoid.title
                font.bold: true
                font.pointSize: Kirigami.Theme.defaultFont.pointSize + 1
            }

            Item { Layout.fillWidth: true }

            PC3.ToolButton {
                icon.name: "view-refresh"
                display: QQC2.AbstractButton.IconOnly
                onClicked: root.refreshMonitors()
                PC3.ToolTip.text: "Refresh monitor list"
                PC3.ToolTip.visible: hovered
                PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }

        Item {
            id: layoutMap
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            Layout.preferredHeight: Math.min(width * (root.monitorLayout.height / Math.max(root.monitorLayout.width, 1)),
                                             Kirigami.Units.gridUnit * 8)
            visible: root.monitors.length > 0

            readonly property real scale: Math.min(width / Math.max(root.monitorLayout.width, 1),
                                                   height / Math.max(root.monitorLayout.height, 1))
            readonly property real mapOffsetX: (width - root.monitorLayout.width * scale) / 2
            readonly property real mapOffsetY: (height - root.monitorLayout.height * scale) / 2

            Repeater {
                model: root.monitors

                delegate: Rectangle {
                    readonly property var geom: modelData.geometry
                    readonly property bool highlighted: modelData.id === root.activeMonitor

                    visible: geom !== null && geom !== undefined
                    x: layoutMap.mapOffsetX + (geom ? (geom.x - root.monitorLayout.x) * layoutMap.scale : 0)
                    y: layoutMap.mapOffsetY + (geom ? (geom.y - root.monitorLayout.y) * layoutMap.scale : 0)
                    width: geom ? geom.width * layoutMap.scale : 0
                    height: geom ? geom.height * layoutMap.scale : 0
                    radius: Kirigami.Units.smallSpacing / 2
                    color: highlighted
                           ? Qt.rgba(Kirigami.Theme.highlightColor.r, Kirigami.Theme.highlightColor.g,
                                     Kirigami.Theme.highlightColor.b, 0.45)
                           : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                                     Kirigami.Theme.textColor.b, 0.10)
                    border.width: highlighted ? 2 : 1
                    border.color: highlighted
                                  ? Kirigami.Theme.highlightColor
                                  : Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g,
                                            Kirigami.Theme.textColor.b, 0.45)

                    PC3.Label {
                        anchors.centerIn: parent
                        text: index + 1
                        color: highlighted ? Kirigami.Theme.highlightedTextColor : Kirigami.Theme.textColor
                        font.bold: highlighted
                        font.pixelSize: Math.max(8, Math.min(parent.height * 0.35, 14))
                        opacity: highlighted ? 1.0 : 0.8
                    }

                    HoverHandler { id: mapHover }

                    PC3.ToolTip.text: {
                        var parts = [modelData.id];
                        if (modelData.position) {
                            parts.push(modelData.position);
                        }
                        if (modelData.resolution) {
                            parts.push(modelData.resolution);
                        }
                        return parts.join(" · ");
                    }
                    PC3.ToolTip.visible: mapHover.hovered
                    PC3.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: monitors

                delegate: ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing

                        Kirigami.Icon {
                            source: "video-display"
                            implicitWidth: Kirigami.Units.iconSizes.smallMedium
                            implicitHeight: Kirigami.Units.iconSizes.smallMedium
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            PC3.Label {
                                text: (index + 1) + "  " + modelData.label
                                color: modelData.id === root.activeMonitor
                                       ? Kirigami.Theme.highlightColor
                                       : Kirigami.Theme.textColor
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            PC3.Label {
                                visible: text !== ""
                                text: {
                                    var parts = [];
                                    if (modelData.position) {
                                        parts.push(modelData.position);
                                    }
                                    if (modelData.resolution) {
                                        parts.push(modelData.resolution);
                                    }
                                    return parts.join(" · ");
                                }
                                opacity: 0.6
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        PC3.Label {
                            text: Math.round(brightnessSlider.displayValue * 100) + "%"
                            font.family: "monospace"
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                            horizontalAlignment: Text.AlignRight
                        }
                    }

                    PC3.Slider {
                        id: brightnessSlider
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        Layout.rightMargin: Kirigami.Units.smallSpacing
                        from: 0.05
                        to: 1.0
                        stepSize: 0.05
                        value: modelData.brightness

                        property string monId: modelData.id
                        property real displayValue: value
                        property Timer debounceTimer: Timer {
                            interval: 500
                            onTriggered: {
                                var cmd = "python3 " + root.helperDir + "/monitor_set.py" +
                                          " --id " + brightnessSlider.monId + " --value " + brightnessSlider.value;
                                setSource.connectedSources = setSource.connectedSources.concat(cmd);
                            }
                        }

                        onMoved: {
                            displayValue = value;
                            root.activeMonitor = monId;
                            if (!pressed) {
                                highlightClearTimer.restart();
                            }
                            debounceTimer.restart();
                        }

                        onPressedChanged: {
                            if (pressed) {
                                root.activeMonitor = monId;
                                highlightClearTimer.stop();
                            } else {
                                highlightClearTimer.restart();
                            }
                        }
                    }

                    Kirigami.Separator {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.smallSpacing
                        visible: index < monitors.length - 1
                    }
                }
            }
        }

        PC3.Label {
            visible: monitors.length === 0 && !root.loading
            text: "No monitors detected.\nMake sure kscreen-doctor is available."
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            opacity: 0.6
        }

        PC3.BusyIndicator {
            visible: root.loading
            running: root.loading
            Layout.alignment: Qt.AlignHCenter
        }
    }

    Plasma5Support.DataSource {
        id: detectSource
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            connectedSources = connectedSources.filter(s => s !== source);
            if (data["exit code"] !== 0) {
                console.error("refresh error:", data.stderr);
                root.loading = false;
                return;
            }
            try {
                var result = JSON.parse(data.stdout);
                var payload = Array.isArray(result)
                    ? { monitors: result, layout: { x: 0, y: 0, width: 1, height: 1 } }
                    : result;
                var newMonitors = [];
                for (var i = 0; i < payload.monitors.length; i++) {
                    var m = payload.monitors[i];
                    newMonitors.push({
                        id: m.id,
                        label: m.label,
                        brightness: m.brightness,
                        position: m.position || "",
                        resolution: m.resolution || "",
                        geometry: m.geometry || null
                    });
                }
                monitors = newMonitors;
                monitorLayout = payload.layout || { x: 0, y: 0, width: 1, height: 1 };
            } catch(e) {
                console.error("parse error:", e, data.stdout);
            }
            root.loading = false;
        }
    }

    Plasma5Support.DataSource {
        id: setSource
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            connectedSources = connectedSources.filter(s => s !== source);
            if (data["exit code"] !== 0) {
                console.error("set brightness error:", data.stderr);
                return;
            }
            try {
                var result = JSON.parse(data.stdout);
                var updated = [];
                for (var i = 0; i < monitors.length; i++) {
                    if (monitors[i].id === result.id) {
                        updated.push(Object.assign({}, monitors[i], { brightness: result.brightness }));
                    } else {
                        updated.push(monitors[i]);
                    }
                }
                monitors = updated;
            } catch(e) {
                console.error("set brightness parse error:", e);
            }
        }
    }

    Component.onCompleted: refreshMonitors()

    onExpandedChanged: {
        if (expanded) {
            refreshMonitors();
        }
    }
}
