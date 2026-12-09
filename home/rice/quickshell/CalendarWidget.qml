import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs

Item {
  id: widget
  required property var shell
  anchors.fill: parent

  readonly property string tool: shell.calendarTool
  readonly property string todayKey: shell.calendarNowKey.substring(0, 10)
  readonly property int nowMinute: widget.minutesOf(shell.calendarNowKey.substring(11, 16))
  readonly property string day: shell.calendarSelectedDate
  readonly property string tab: shell.calendarTab
  readonly property bool busy: shell.calendarActionRunning
  readonly property var weekDays: {
    const first = widget.weekStart(widget.day);
    const days = [];
    for (let offset = 0; offset < 7; offset++) days.push(widget.shiftKey(first, offset));
    return days;
  }
  property string editingKey: ""
  // Item opened from the hour grid; list rows edit in place instead.
  property string selectedJson: ""
  property bool undatedOpen: false
  property var preview: null
  property string previewError: ""
  property string previewFor: ""
  // A clicked slot fills only the date and time; a missing title is the next
  // step there, not an error.
  readonly property bool needsTitle: widget.previewError === "Title is empty"
  readonly property bool showError: widget.previewError.length > 0 && !widget.needsTitle && shell.calendarQuickDraft.trim().length > 0
  property int overdueCount: 0
  property int undatedCount: 0
  property int todayLanes: 0
  property string listId: ""
  property string listQuery: ""
  property bool listDoneOpen: false
  property int listDoneCount: 0
  property int weekLanes: 0

  // One spacing scale and one type scale for the whole widget.
  readonly property int s1: 4
  readonly property int s2: 8
  readonly property int s3: 12
  readonly property int s4: 16
  readonly property int s6: 24
  readonly property int textSmall: 12
  readonly property int textMeta: 13
  readonly property int textBody: 15
  readonly property int textHeading: 20
  readonly property int timeColumn: 76
  readonly property int sideWidth: 380
  readonly property int hourHeight: 48
  readonly property int dayStartHour: 9
  readonly property int earliestStartHour: 6
  readonly property int laneHeight: 24
  readonly property int maxLanes: 3
  readonly property int minBlockMinutes: 20

  function fold(text) {
    const map = {"ą": "a", "ć": "c", "ę": "e", "ł": "l", "ń": "n", "ó": "o", "ś": "s", "ź": "z", "ż": "z"};
    return String(text || "").toLowerCase().replace(/[ąćęłńóśźż]/g, c => map[c]);
  }
  function keyOf(item) {
    return String(item.href || item.noteId || item.title) + "|" + (item.recurrenceId || "") + "|" + (item.date || "");
  }
  function dateOf(key) {
    return shell.calendarDateFromKey(key);
  }
  function format(key, pattern) {
    const parsed = widget.dateOf(key);
    return parsed ? Qt.formatDateTime(parsed, pattern) : "";
  }
  function shiftKey(key, days) {
    const parsed = widget.dateOf(key);
    if (!parsed) return "";
    parsed.setDate(parsed.getDate() + days);
    return shell.dateKey(parsed);
  }
  function weekStart(key) {
    const parsed = widget.dateOf(key);
    return parsed ? widget.shiftKey(key, -((parsed.getDay() + 6) % 7)) : key;
  }
  function shiftMonth(key, months) {
    const parsed = widget.dateOf(key);
    if (!parsed) return key;
    const target = new Date(parsed.getFullYear(), parsed.getMonth() + months, 1, 12);
    const last = new Date(target.getFullYear(), target.getMonth() + 1, 0, 12).getDate();
    target.setDate(Math.min(parsed.getDate(), last));
    return shell.dateKey(target);
  }
  // Calendar colors come from other apps; a near-black one (Bespotted) would
  // vanish on this dark panel, so dark colors are lifted until they show.
  function calendarColor(item) {
    const found = (shell.calendarCalendars || []).find(cal => cal.id === item.calendarId);
    if (!found || !found.color) return String(Theme.muted);
    let color = Qt.color(found.color);
    const light = c => 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    for (let step = 0; step < 6 && light(color) < 0.35; step++) color = Qt.lighter(color, 1.5);
    return String(color);
  }
  function tint(hex, alpha) {
    const color = Qt.color(hex);
    return Qt.rgba(color.r, color.g, color.b, alpha);
  }
  function minutesOf(clock) {
    const parts = String(clock || "").split(":");
    return parts.length === 2 ? Number(parts[0]) * 60 + Number(parts[1]) : -1;
  }
  function clock(minutes) {
    const value = Math.max(0, Math.min(1439, minutes));
    return String(Math.floor(value / 60)).padStart(2, "0") + ":" + String(value % 60).padStart(2, "0");
  }
  function periodLabel() {
    if (widget.tab === "lists") return "Lists";
    if (widget.tab === "month") return widget.format(widget.day, "MMMM yyyy");
    if (widget.tab === "week") return widget.format(widget.weekDays[0], "d MMM") + " - " + widget.format(widget.weekDays[6], "d MMM");
    return widget.format(widget.day, "dddd, d MMMM");
  }
  function step(direction) {
    if (widget.tab === "lists") return;
    if (widget.tab === "month") shell.selectCalendarDate(widget.shiftMonth(widget.day, direction), true);
    else shell.shiftCalendarSelectedDate(widget.tab === "week" ? 7 * direction : direction);
  }
  function openDay(key, json) {
    shell.selectCalendarDate(key, true);
    shell.calendarTab = "today";
    if (json) widget.select(json);
    else widget.editingKey = "";
  }
  function select(json) {
    const item = JSON.parse(json);
    if (item.note) {
      shell.openCalendarNote(item.noteId);
      return;
    }
    widget.selectedJson = json;
    widget.editingKey = widget.keyOf(item);
  }
  function closeEditor() {
    widget.editingKey = "";
    widget.selectedJson = "";
  }

  // A day split the way the hour grid draws it. Timed events and timed tasks
  // become blocks clipped to this day; all-day events and tasks without a time
  // go to the strip above the grid, so nothing is dropped.
  function dayParts(key, hideCompleted) {
    const timed = [];
    const allDay = [];
    const tasks = [];
    for (const event of shell.calendarEvents) {
      if (event.note || shell.calendarTaskIsGeneral(event) || !shell.calendarItemCovers(event, key)) continue;
      if (hideCompleted && event.completed) continue;
      if (event.task) {
        const start = widget.minutesOf(event.startTime);
        if (start >= 0 && event.date === key) timed.push({item: event, start: start, end: start + 30});
        else tasks.push(event);
        continue;
      }
      if (event.allDay) {
        allDay.push(event);
        continue;
      }
      const startsHere = event.date === key;
      const endsHere = !event.spanEnd || event.spanEnd === key;
      const start = startsHere ? widget.minutesOf(event.startTime) : 0;
      let end = endsHere && event.endTime ? widget.minutesOf(event.endTime) : 1440;
      if (endsHere && !event.endTime) end = start + 60;
      if (end <= start) end = 1440;
      timed.push({item: event, start: Math.max(0, start), end: Math.min(1440, end), before: !startsHere, after: !endsHere});
    }
    const byTitle = (a, b) => String(a.title || "").localeCompare(String(b.title || ""));
    allDay.sort(byTitle);
    tasks.sort((a, b) => Number(Boolean(a.completed)) - Number(Boolean(b.completed)) || byTitle(a, b));
    return {timed: timed, allDay: allDay, tasks: tasks};
  }
  // Overlapping blocks sit side by side. Blocks that overlap directly or via
  // a chain form one group and share its column count, so widths line up.
  // Same rules as layoutDay in Tocano's TimelineLayout.kt.
  function layoutDay(segments) {
    const visualEnd = segment => Math.max(segment.end, segment.start + widget.minBlockMinutes);
    const sorted = segments.slice().sort((a, b) => a.start - b.start || visualEnd(b) - visualEnd(a)
      || String(a.item.title || "").localeCompare(String(b.item.title || "")));
    const result = [];
    let group = [];
    let columnEnds = [];
    let groupEnd = -1;
    const flush = () => {
      for (const entry of group) result.push(Object.assign({}, entry.segment, {column: entry.column, columns: columnEnds.length}));
      group = [];
      columnEnds = [];
    };
    for (const segment of sorted) {
      if (group.length > 0 && segment.start >= groupEnd) flush();
      const end = visualEnd(segment);
      let column = columnEnds.findIndex(columnEnd => columnEnd <= segment.start);
      if (column < 0) {
        column = columnEnds.length;
        columnEnds.push(end);
      } else {
        columnEnds[column] = end;
      }
      group.push({segment: segment, column: column});
      groupEnd = group.length === 1 ? end : Math.max(groupEnd, end);
    }
    if (group.length > 0) flush();
    return result;
  }
  function blockEntries(days, hideCompleted) {
    const blocks = [];
    const strip = [];
    let lanes = 0;
    days.forEach((key, dayIndex) => {
      const parts = widget.dayParts(key, hideCompleted);
      for (const block of widget.layoutDay(parts.timed)) {
        const item = block.item;
        blocks.push({key: widget.keyOf(item) + "@" + key, data: {
          json: JSON.stringify(item),
          key: widget.keyOf(item),
          day: key,
          dayIndex: dayIndex,
          start: block.start,
          end: block.end,
          before: Boolean(block.before),
          movable: !item.task && Boolean(item.href) && !item.readOnly && item.source !== "Obsidian" && !block.before && !block.after,
          column: block.column,
          columns: block.columns,
          title: item.title || "",
          time: item.startTime ? (item.task || !item.endTime || block.before || block.after ? item.startTime : item.startTime + " - " + item.endTime) : "",
          task: Boolean(item.task),
          completed: Boolean(item.completed),
          color: widget.calendarColor(item)
        }});
      }
      const stripItems = parts.allDay.concat(days.length > 1 ? parts.tasks : []);
      const shown = stripItems.length > widget.maxLanes ? stripItems.slice(0, widget.maxLanes - 1) : stripItems;
      shown.forEach((item, lane) => strip.push({key: widget.keyOf(item) + "@" + key, data: {
        json: JSON.stringify(item),
        day: key,
        dayIndex: dayIndex,
        lane: lane,
        title: item.title || "",
        task: Boolean(item.task),
        completed: Boolean(item.completed),
        color: widget.calendarColor(item),
        more: 0
      }}));
      if (shown.length < stripItems.length) {
        strip.push({key: "more@" + key, data: {day: key, dayIndex: dayIndex, lane: shown.length, more: stripItems.length - shown.length}});
      }
      lanes = Math.max(lanes, Math.min(stripItems.length, widget.maxLanes));
    });
    return {blocks: blocks, strip: strip, lanes: lanes};
  }

  // Lists are ListModels updated in place by key, so a refresh only touches
  // the entries whose data changed: no rebuilt delegates, no lost hover, no
  // reset editor, no scroll jump.
  function sync(model, entries) {
    const seen = {};
    const wanted = entries.map(entry => {
      let key = entry.key;
      while (seen[key]) key += "+";
      seen[key] = true;
      return {key: key, json: JSON.stringify(entry.data)};
    });
    const keep = {};
    for (const entry of wanted) keep[entry.key] = true;
    for (let index = model.count - 1; index >= 0; index--) {
      if (!keep[model.get(index).key]) model.remove(index);
    }
    for (let index = 0; index < wanted.length; index++) {
      const entry = wanted[index];
      if (index < model.count && model.get(index).key === entry.key) {
        if (model.get(index).json !== entry.json) model.setProperty(index, "json", entry.json);
        continue;
      }
      let found = -1;
      for (let other = index + 1; other < model.count; other++) {
        if (model.get(other).key === entry.key) { found = other; break; }
      }
      if (found >= 0) {
        model.move(found, index, 1);
        if (model.get(index).json !== entry.json) model.setProperty(index, "json", entry.json);
      } else {
        model.insert(index, {key: entry.key, json: entry.json});
      }
    }
  }
  function rows(items) {
    return items.map(item => ({key: widget.keyOf(item), data: item}));
  }
  function rebuild() {
    const events = shell.calendarEvents;
    if (widget.tab === "today") {
      const overdue = events
        .filter(item => item.task && !item.completed && item.date && item.date < widget.todayKey && !shell.calendarTaskIsGeneral(item))
        .sort((a, b) => a.date.localeCompare(b.date) || String(a.title).localeCompare(String(b.title)));
      const undated = events
        .filter(item => item.task && !item.completed && !item.date && !shell.calendarTaskIsGeneral(item))
        .sort((a, b) => String(a.source).localeCompare(String(b.source)) || String(a.title).localeCompare(String(b.title)));
      const grid = widget.blockEntries([widget.day], false);
      widget.overdueCount = overdue.length;
      widget.undatedCount = undated.length;
      widget.todayLanes = grid.lanes;
      widget.sync(todayBlocks, grid.blocks);
      widget.sync(todayStrip, grid.strip);
      widget.sync(overdueModel, widget.rows(overdue));
      widget.sync(tasksModel, widget.rows(widget.dayParts(widget.day, false).tasks));
      widget.sync(notesModel, widget.rows(events.filter(item => item.note && item.date === widget.day)));
      widget.sync(undatedModel, widget.rows(widget.undatedOpen ? undated : []));
    } else if (widget.tab === "week") {
      const grid = widget.blockEntries(widget.weekDays, true);
      widget.weekLanes = grid.lanes;
      widget.sync(weekBlocks, grid.blocks);
      widget.sync(weekStrip, grid.strip);
    } else if (widget.tab === "lists") {
      widget.rebuildLists();
    } else {
      widget.rebuildMonth();
    }
  }
  // Lists tab: every task list, Ideas and the other lists hidden from the
  // calendar views included. A search looks through all lists at once.
  function rebuildLists() {
    const tasks = shell.calendarEvents.filter(item => item.task);
    const open = {};
    const any = {};
    for (const task of tasks) {
      any[task.taskListId] = true;
      if (!task.completed) open[task.taskListId] = (open[task.taskListId] || 0) + 1;
    }
    const lists = shell.calendarTaskLists.filter(list => !list.readOnly || any[list.id]).map(list => ({key: list.id, data: {id: list.id, name: list.name, readOnly: list.readOnly, count: open[list.id] || 0}}));
    lists.unshift({key: "", data: {id: "", name: "All lists", readOnly: true, count: Object.values(open).reduce((sum, value) => sum + value, 0)}});
    widget.sync(listsModel, lists);
    if (widget.listId && !shell.calendarTaskLists.some(list => list.id === widget.listId)) widget.listId = "";
    const needle = widget.fold(widget.listQuery.trim());
    const shown = tasks.filter(item => needle ? widget.fold(item.title).includes(needle) : (!widget.listId || item.taskListId === widget.listId));
    const order = (a, b) => (a.date ? 0 : 1) - (b.date ? 0 : 1) || String(a.date || "").localeCompare(String(b.date || ""))
      || String(a.title || "").localeCompare(String(b.title || ""));
    const done = shown.filter(item => item.completed).sort(order);
    widget.listDoneCount = done.length;
    widget.sync(listOpenModel, widget.rows(shown.filter(item => !item.completed).sort(order)));
    widget.sync(listDoneModel, widget.rows(widget.listDoneOpen ? done : []));
  }
  function addToList(text) {
    const title = text.trim();
    if (!title || !widget.listId || widget.busy) return false;
    shell.runCalendarAction([widget.tool, "add-overall-task", widget.listId, "-", title]);
    return true;
  }
  function rebuildMonth() {
    const selected = widget.dateOf(widget.day);
    if (!selected) return;
    const first = widget.weekStart(shell.dateKey(new Date(selected.getFullYear(), selected.getMonth(), 1, 12)));
    const cells = [];
    for (let offset = 0; offset < 42; offset++) {
      const key = widget.shiftKey(first, offset);
      const parts = widget.dayParts(key, true);
      const timed = parts.timed.slice().sort((a, b) => a.start - b.start || String(a.item.title).localeCompare(String(b.item.title)))
        .map(segment => ({item: segment.item, time: segment.item.startTime && !segment.before ? segment.item.startTime : ""}));
      const entries = parts.allDay.map(item => ({item: item, time: ""})).concat(timed, parts.tasks.map(item => ({item: item, time: ""})));
      cells.push({key: key, data: {
        key: key,
        number: Number(key.substring(8, 10)),
        inMonth: key.substring(0, 7) === widget.day.substring(0, 7),
        today: key === widget.todayKey,
        selected: key === widget.day,
        items: entries.slice(0, 3).map(entry => ({
          title: entry.item.title || "",
          time: entry.time,
          task: Boolean(entry.item.task),
          completed: Boolean(entry.item.completed),
          color: widget.calendarColor(entry.item)
        })),
        more: Math.max(0, entries.length - 3)
      }});
    }
    widget.sync(monthModel, cells);
  }

  // Calendars a new event can go to; the default matches calendar.sh.
  readonly property var eventCalendars: (shell.calendarCalendars || []).filter(cal => !cal.readOnly && (cal.components || []).includes("VEVENT"))
  function defaultEventCalendar() {
    const calendars = widget.eventCalendars;
    for (const name of ["synced calendar", "personal"]) {
      const found = calendars.find(cal => widget.fold(cal.name) === name);
      if (found) return found.id;
    }
    return calendars.length > 0 ? calendars[0].id : "";
  }
  function addEvent(key, start, end, title, calendarId) {
    if (widget.busy || !title.trim()) return false;
    const args = [widget.tool, "add-event"];
    if (calendarId) args.push("--calendar=" + calendarId);
    args.push(key, title.trim(), widget.clock(start), widget.clock(end));
    shell.runCalendarAction(args);
    return true;
  }
  // Drag on the grid: a series moves as a whole, the same as the editor.
  function moveEvent(item, key, start, end) {
    if (widget.busy) return;
    const startTime = widget.clock(start);
    const endTime = widget.clock(end);
    if (key === item.date && startTime === item.startTime && endTime === item.endTime) return;
    const args = [widget.tool, "edit-event"];
    if (item.recurring && item.recurrenceId) args.push("--occurrence=" + item.recurrenceId);
    args.push(item.href, key, item.title, startTime, endTime);
    widget.patchLocal(item, {date: key, startTime: startTime, endTime: endTime});
    shell.runCalendarAction(args);
  }

  // Same date words as the quick-add grammar in calendar.sh, for the editor's
  // date field. Returns "-" for no date and "" when the text is not a date.
  function parseDay(text) {
    const word = widget.fold(text).trim();
    if (word === "" || word === "-" || word === "none") return "-";
    const relative = {dzis: 0, today: 0, jutro: 1, tomorrow: 1, pojutrze: 2};
    if (relative[word] !== undefined) return widget.shiftKey(widget.todayKey, relative[word]);
    const weekdays = {pn: 1, wt: 2, sr: 3, czw: 4, pt: 5, sb: 6, nd: 0, mon: 1, tue: 2, wed: 3, thu: 4, fri: 5, sat: 6, sun: 0};
    if (weekdays[word] !== undefined) {
      const today = widget.dateOf(widget.todayKey);
      return widget.shiftKey(widget.todayKey, ((weekdays[word] - today.getDay() + 6) % 7) + 1);
    }
    if (/^\d{4}-\d{2}-\d{2}$/.test(word)) return widget.dateOf(word) ? word : "";
    const match = word.match(/^(\d{1,2})\.(\d{1,2})(?:\.(\d{4}))?$/);
    if (!match) return "";
    const year = match[3] ? Number(match[3]) : Number(widget.todayKey.substring(0, 4));
    let key = year + "-" + String(match[2]).padStart(2, "0") + "-" + String(match[1]).padStart(2, "0");
    if (!widget.dateOf(key)) return "";
    if (!match[3] && key < widget.todayKey) key = (year + 1) + key.substring(4);
    return key;
  }

  function requestPreview() {
    const text = shell.calendarQuickDraft.trim();
    if (text.length === 0) {
      widget.preview = null;
      widget.previewError = "";
      return;
    }
    if (parseProcess.running) {
      parseProcess.queued = true;
      return;
    }
    widget.previewFor = text;
    parseProcess.exec([widget.tool, "parse", text]);
  }
  function submitQuick() {
    const text = shell.calendarQuickDraft.trim();
    if (text.length === 0 || widget.busy) return;
    if (widget.previewFor === text && widget.previewError.length > 0) return;
    shell.runCalendarAction([widget.tool, "add", text]);
  }
  function moveTask(item, key) {
    if (widget.busy) return;
    widget.patchLocal(item, {date: key === "-" ? "" : key});
    shell.runCalendarAction([widget.tool, "edit-overall-task", item.href, key, item.title]);
  }
  // Shows an edit right away; the refresh after the action replaces it with
  // what the server stored. A series edit changes every occurrence, but only
  // the edited one moves to the new day.
  function patchLocal(item, patch) {
    shell.calendarEvents = shell.calendarEvents.map(event => {
      if (event.href !== item.href) return event;
      if (widget.keyOf(event) === widget.keyOf(item)) return Object.assign({}, event, patch);
      if (!item.recurring) return event;
      const shared = Object.assign({}, patch);
      delete shared.date;
      return Object.assign({}, event, shared);
    });
  }
  function handleKey(event) {
    const control = event.modifiers & Qt.ControlModifier;
    const alt = event.modifiers & Qt.AltModifier;
    const tabs = {[Qt.Key_1]: "today", [Qt.Key_2]: "week", [Qt.Key_3]: "month", [Qt.Key_4]: "lists"};
    if (control && tabs[event.key]) {
      shell.calendarTab = tabs[event.key];
    } else if (alt && event.key === Qt.Key_Left) {
      widget.step(-1);
    } else if (alt && event.key === Qt.Key_Right) {
      widget.step(1);
    } else if (control && event.key === Qt.Key_Z && shell.calendarQuickDraft.length === 0) {
      shell.undoCalendarChange();
    } else if (event.key === Qt.Key_Escape && widget.editingKey.length > 0) {
      widget.closeEditor();
    } else {
      return;
    }
    event.accepted = true;
  }

  ListModel { id: todayBlocks }
  ListModel { id: todayStrip }
  ListModel { id: weekBlocks }
  ListModel { id: weekStrip }
  ListModel { id: overdueModel }
  ListModel { id: tasksModel }
  ListModel { id: notesModel }
  ListModel { id: undatedModel }
  ListModel { id: monthModel }
  ListModel { id: listsModel }
  ListModel { id: listOpenModel }
  ListModel { id: listDoneModel }

  Process {
    id: parseProcess
    property bool queued: false
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const payload = JSON.parse(text);
          widget.preview = payload.ok === false ? null : payload;
          widget.previewError = payload.ok === false ? (payload.error || "Could not read this") : "";
        } catch (error) {
          widget.preview = null;
          widget.previewError = "";
        }
      }
    }
    onExited: {
      if (parseProcess.queued) {
        parseProcess.queued = false;
        widget.requestPreview();
      }
    }
  }
  Timer {
    id: parseTimer
    interval: 200
    onTriggered: widget.requestPreview()
  }
  Connections {
    target: widget.shell
    function onCalendarQuickDraftChanged() {
      if (widget.shell.calendarQuickDraft.trim().length === 0) {
        widget.preview = null;
        widget.previewError = "";
      }
      parseTimer.restart();
    }
    function onCalendarEventsChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarCalendarsChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarTaskListsChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarNowKeyChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarSelectedDateChanged() { Qt.callLater(widget.rebuild); }
    function onCalendarTabChanged() { Qt.callLater(widget.rebuild); }
  }
  onUndatedOpenChanged: Qt.callLater(widget.rebuild)
  onListIdChanged: Qt.callLater(widget.rebuild)
  onListQueryChanged: Qt.callLater(widget.rebuild)
  onListDoneOpenChanged: Qt.callLater(widget.rebuild)
  Component.onCompleted: {
    widget.rebuild();
    Qt.callLater(() => quickField.forceActiveFocus());
  }
  Keys.onPressed: event => widget.handleKey(event)

  component Label: Text {
    color: Theme.text
    font.family: Theme.fontSans
    font.pixelSize: widget.textBody
  }

  component Button: Rectangle {
    id: button
    property string label: ""
    property bool active: false
    property bool enabledButton: true
    property bool quiet: false
    signal clicked()
    implicitWidth: buttonText.implicitWidth + 2 * widget.s3
    implicitHeight: 32
    radius: 8
    color: active ? Theme.accent : (buttonMouse.containsMouse && enabledButton ? widget.shell.hoverSurface : (quiet ? "transparent" : widget.shell.hoverSurface))
    opacity: enabledButton ? 1 : 0.4
    Text {
      id: buttonText
      anchors.centerIn: parent
      text: button.label
      color: button.active ? Theme.background : Theme.text
      font.family: Theme.fontSans
      font.pixelSize: widget.textMeta
      font.weight: button.active ? Font.DemiBold : Font.Normal
    }
    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      enabled: button.enabledButton
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }

  component Field: TextField {
    implicitHeight: 36
    leftPadding: widget.s3
    rightPadding: widget.s3
    color: Theme.text
    placeholderTextColor: Theme.muted
    font.family: Theme.fontSans
    font.pixelSize: widget.textMeta + 1
    cursorDelegate: widget.shell.themedCursor
    selectionColor: Theme.accent
    selectedTextColor: Theme.background
    selectByMouse: true
    background: Rectangle {
      radius: 8
      color: widget.shell.hoverSurface
      border.color: parent.activeFocus ? Theme.accent : "transparent"
      border.width: 1
    }
  }

  component Section: Text {
    Layout.fillWidth: true
    Layout.topMargin: widget.s6
    Layout.bottomMargin: widget.s1
    Layout.leftMargin: widget.s2
    color: Theme.muted
    font.family: Theme.fontSans
    font.pixelSize: widget.textSmall
    font.weight: Font.DemiBold
    font.letterSpacing: 0.8
  }

  component Dot: Rectangle {
    property bool ring: false
    property color tint: Theme.muted
    implicitWidth: 8
    implicitHeight: 8
    radius: 4
    color: ring ? "transparent" : tint
    border.color: tint
    border.width: ring ? 1.5 : 0
  }

  component Check: Rectangle {
    id: checkBox
    property var item: ({})
    property bool overdue: false
    readonly property bool canTick: Boolean(item.href) && !item.readOnly && !item.completed
    implicitWidth: 16
    implicitHeight: 16
    radius: 8
    color: item.completed ? Theme.success : (checkMouse.containsMouse ? Theme.accentSoft : "transparent")
    border.color: item.completed ? Theme.success : (overdue ? Theme.danger : widget.shell.secondaryText)
    border.width: 1.5
    Text {
      anchors.centerIn: parent
      visible: Boolean(checkBox.item.completed)
      text: "✓"
      color: Theme.background
      font.pixelSize: 11
      font.bold: true
    }
    MouseArea {
      id: checkMouse
      anchors.fill: parent
      anchors.margins: -6
      hoverEnabled: true
      enabled: checkBox.canTick
      cursorShape: Qt.PointingHandCursor
      onClicked: widget.shell.completeCalendarTask(checkBox.item.href)
    }
  }

  // A list row for the side panel: when, check box, title (wrapped) and its
  // list underneath. Opens its editor in place.
  component ItemRow: ColumnLayout {
    id: row
    required property string json
    property bool overdue: false
    property bool showDate: false
    readonly property var item: JSON.parse(json)
    readonly property bool late: row.overdue || (row.showDate && Boolean(row.item.date) && row.item.date < widget.todayKey && !row.item.completed)
    readonly property string rowKey: widget.keyOf(item)
    readonly property bool editing: widget.editingKey === rowKey
    readonly property bool editable: Boolean(item.href) && !item.readOnly && item.source !== "Obsidian"
    readonly property var repeats: ["none", "daily", "weekly", "monthly", "yearly"]
    property string repeatValue: "none"
    Layout.fillWidth: true
    spacing: 0
    Component.onCompleted: if (row.editing) row.fillEditor()
    onEditingChanged: if (row.editing) row.fillEditor()
    onRowKeyChanged: if (row.editing) row.fillEditor()

    function fillEditor() {
      titleField.text = item.title || "";
      dateField.text = item.date || "";
      startField.text = item.task || item.allDay ? "" : (item.startTime || "");
      endField.text = item.task || item.allDay ? "" : (item.endTime || "");
      row.repeatValue = item.repeat || "none";
      editError.text = "";
      if (row.editable) Qt.callLater(() => titleField.forceActiveFocus());
    }
    function toggleEditor() {
      if (item.note) {
        widget.shell.openCalendarNote(item.noteId);
        return;
      }
      widget.selectedJson = "";
      widget.editingKey = row.editing ? "" : row.rowKey;
    }
    function save() {
      const title = titleField.text.trim();
      const key = widget.parseDay(dateField.text);
      if (title.length === 0) { editError.text = "Title is empty"; return; }
      if (key === "") { editError.text = "Date: use 2026-12-08, 8.12, jutro, pt"; return; }
      const args = [widget.tool];
      let patch = null;
      if (item.task) {
        args.push("edit-overall-task");
        if (row.repeatValue !== (item.repeat || "none")) args.push("--repeat=" + row.repeatValue);
        args.push(item.href, key, title);
        patch = {title: title, date: key === "-" ? "" : key};
      } else {
        if (key === "-") { editError.text = "An event needs a date"; return; }
        const start = startField.text.trim();
        const end = start ? endField.text.trim() : "";
        if ((start && !/^\d{1,2}:\d{2}$/.test(start)) || (end && !/^\d{1,2}:\d{2}$/.test(end))) {
          editError.text = "Time: use 9:30, or leave Start empty for all day";
          return;
        }
        args.push("edit-event");
        if (row.repeatValue !== (item.repeat || "none")) args.push("--repeat=" + row.repeatValue);
        if (item.recurring && item.recurrenceId) args.push("--occurrence=" + item.recurrenceId);
        args.push(item.href, key, title);
        if (start) args.push(start.padStart(5, "0"));
        if (end) args.push(end.padStart(5, "0"));
        const oldLength = widget.minutesOf(item.endTime) - widget.minutesOf(item.startTime);
        const startMinute = widget.minutesOf(start);
        patch = {
          title: title,
          date: key,
          allDay: !start,
          startTime: start ? widget.clock(startMinute) : null,
          endTime: !start ? null : (end ? widget.clock(widget.minutesOf(end)) : widget.clock(startMinute + (oldLength > 0 ? oldLength : 60))),
        };
        if (item.spanEnd) patch = null;
      }
      if (patch) widget.patchLocal(item, patch);
      widget.closeEditor();
      widget.shell.runCalendarAction(args);
    }
    function remove(occurrenceOnly) {
      const args = [widget.tool, "delete-item"];
      if (occurrenceOnly && item.recurrenceId) args.push("--occurrence=" + item.recurrenceId);
      args.push(item.href);
      widget.closeEditor();
      widget.shell.runCalendarAction(args);
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: Math.max(36, rowText.implicitHeight + 2 * widget.s2)
      radius: 8
      color: row.editing || rowMouse.containsMouse ? widget.shell.hoverSurface : "transparent"

      MouseArea {
        id: rowMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.toggleEditor()
      }
      Text {
        x: widget.s2
        y: widget.s2 + 1
        width: widget.timeColumn - widget.s2
        text: row.overdue || (row.showDate && row.item.date) ? widget.format(row.item.date, "d MMM")
          : (row.item.task || row.item.note ? "" : (row.item.allDay ? "All day" : (row.item.startTime || "")))
        color: row.late ? Theme.danger : widget.shell.secondaryText
        font.family: Theme.fontSans
        font.pixelSize: widget.textMeta
        elide: Text.ElideRight
      }
      Check {
        x: widget.timeColumn
        y: widget.s2 + 2
        visible: Boolean(row.item.task)
        item: row.item
        overdue: row.late
      }
      Text {
        visible: Boolean(row.item.note)
        x: widget.timeColumn
        y: widget.s2
        text: "✎"
        color: Theme.accent
        font.pixelSize: widget.textBody
      }
      Column {
        id: rowText
        x: widget.timeColumn + 16 + widget.s3
        y: widget.s2
        width: parent.width - x - widget.s2
        spacing: 2
        Text {
          width: parent.width
          text: row.item.title || ""
          wrapMode: Text.Wrap
          color: row.item.completed ? Theme.muted : Theme.text
          font.strikeout: Boolean(row.item.completed)
          font.family: Theme.fontSans
          font.pixelSize: widget.textBody - 1
        }
        Row {
          spacing: widget.s1 + 2
          Dot {
            anchors.verticalCenter: parent.verticalCenter
            visible: !row.item.note
            tint: widget.calendarColor(row.item)
            ring: Boolean(row.item.task)
          }
          Text {
            text: (row.item.note ? String(row.item.source || "Note").split("/").pop() : (row.item.source || ""))
              + (row.item.recurring ? " ↻" : "") + (row.item.readOnly ? "  " : "")
            color: widget.shell.secondaryText
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall
          }
        }
      }
    }

    Item {
      visible: row.editing
      Layout.fillWidth: true
      implicitHeight: editColumn.implicitHeight + 2 * widget.s3

      ColumnLayout {
        id: editColumn
        x: widget.s2
        y: widget.s3
        width: parent.width - 2 * widget.s2
        spacing: widget.s2

        Text {
          visible: !row.editable
          Layout.fillWidth: true
          text: row.item.source === "Obsidian" ? "From an Obsidian file: edit it in Obsidian." : (row.item.source || "This calendar") + " is read-only."
          color: widget.shell.secondaryText
          font.family: Theme.fontSans
          font.pixelSize: widget.textMeta
          wrapMode: Text.Wrap
        }
        Field {
          id: titleField
          visible: row.editable
          Layout.fillWidth: true
          placeholderText: "Title"
          Keys.onReturnPressed: row.save()
          Keys.onEnterPressed: row.save()
        }
        Flow {
          visible: row.editable
          Layout.fillWidth: true
          spacing: widget.s2
          Field {
            id: dateField
            width: 150
            placeholderText: row.item.task ? "Date, empty = none" : "Date"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Field {
            id: startField
            visible: !row.item.task
            width: 80
            placeholderText: "Start"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Field {
            id: endField
            visible: !row.item.task
            width: 80
            placeholderText: "End"
            Keys.onReturnPressed: row.save()
            Keys.onEnterPressed: row.save()
          }
          Button {
            label: row.repeatValue === "none" ? "No repeat" : "Repeats " + row.repeatValue
            enabledButton: row.repeatValue !== "custom"
            onClicked: row.repeatValue = row.repeats[(row.repeats.indexOf(row.repeatValue) + 1) % row.repeats.length]
          }
        }
        Text {
          id: editError
          visible: text.length > 0
          Layout.fillWidth: true
          wrapMode: Text.Wrap
          color: Theme.danger
          font.family: Theme.fontSans
          font.pixelSize: widget.textMeta
        }
        Flow {
          Layout.fillWidth: true
          spacing: widget.s2
          Button {
            visible: row.editable
            label: "Save"
            active: true
            enabledButton: !widget.busy
            onClicked: row.save()
          }
          Button {
            visible: row.editable && Boolean(row.item.task) && !row.item.recurring && !row.item.completed
            label: "Tomorrow"
            enabledButton: !widget.busy
            onClicked: { widget.closeEditor(); widget.moveTask(row.item, widget.shiftKey(widget.todayKey, 1)); }
          }
          Button {
            visible: row.editable && Boolean(row.item.task) && !row.item.recurring && !row.item.completed && Boolean(row.item.date)
            label: "No date"
            enabledButton: !widget.busy
            onClicked: { widget.closeEditor(); widget.moveTask(row.item, "-"); }
          }
          Button {
            visible: row.editable && Boolean(row.item.recurring) && !row.item.task
            label: "Delete this day"
            quiet: true
            enabledButton: !widget.busy
            onClicked: row.remove(true)
          }
          Button {
            visible: row.editable
            label: row.item.recurring && !row.item.task ? "Delete series" : "Delete"
            quiet: true
            enabledButton: !widget.busy
            onClicked: row.remove(false)
          }
          Button {
            label: "Close"
            quiet: true
            onClicked: widget.closeEditor()
          }
        }
      }
    }
  }

  // Hour grid shared by Today (one day) and Week (seven): hour axis on the
  // left, an all-day strip on top, blocks placed by start and length,
  // overlapping blocks side by side, a now line, click empty space to add.
  component HourGrid: ColumnLayout {
    id: grid
    property var days: []
    property ListModel blocks
    property ListModel strip
    property int lanes: 0
    property bool headers: false
    readonly property int gutter: 52
    readonly property real columnWidth: (width - gutter) / Math.max(1, days.length)
    readonly property string firstDay: days.length > 0 ? days[0] : ""
    // 9:00 to 24:00 fills the view; the night is there above, by scrolling.
    readonly property real hourHeight: Math.max(widget.hourHeight, flick.height / (24 - widget.dayStartHour))
    property bool userScrolled: false
    // The slot being picked with the mouse, in minutes; selDay -1 = none.
    property int selDay: -1
    property int selStart: 0
    property int selEnd: 0
    property bool selecting: false
    property bool formOpen: false
    spacing: 0

    function minuteAt(y, step) {
      return Math.max(0, Math.min(1440, Math.round(y / grid.hourHeight * 60 / step) * step));
    }
    function dayAt(x) {
      return Math.max(0, Math.min(grid.days.length - 1, Math.floor((x - grid.gutter) / grid.columnWidth)));
    }
    function clearSlot() {
      grid.selDay = -1;
      grid.selecting = false;
      grid.formOpen = false;
      slotTitle.text = "";
    }
    function saveSlot() {
      if (widget.addEvent(grid.days[grid.selDay], grid.selStart, grid.selEnd, slotTitle.text, slotForm.calendarId))
        grid.clearSlot();
    }

    // Opens at 9:00, or earlier when something visible starts before it,
    // but never above 6:00. Later data refreshes leave the scroll alone.
    function scrollToStart() {
      let minute = widget.dayStartHour * 60;
      for (let index = 0; index < grid.blocks.count; index++) {
        const block = JSON.parse(grid.blocks.get(index).json);
        if (!block.before) minute = Math.min(minute, block.start - 30);
      }
      minute = Math.max(widget.earliestStartHour * 60, Math.floor(minute / 30) * 30);
      flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, minute / 60 * grid.hourHeight));
    }
    function rescroll() {
      if (!grid.userScrolled) Qt.callLater(grid.scrollToStart);
    }
    onFirstDayChanged: {
      grid.clearSlot();
      grid.userScrolled = false;
      grid.rescroll();
    }
    onHourHeightChanged: grid.rescroll()
    Component.onCompleted: grid.rescroll()
    Connections {
      target: grid.blocks
      function onCountChanged() { grid.rescroll(); }
    }

    Item {
      visible: grid.headers
      Layout.fillWidth: true
      Layout.preferredHeight: grid.headers ? 52 : 0
      Repeater {
        model: grid.days
        delegate: Rectangle {
          required property string modelData
          required property int index
          readonly property bool isToday: modelData === widget.todayKey
          x: grid.gutter + index * grid.columnWidth
          width: grid.columnWidth
          height: 48
          radius: 8
          color: headMouse.containsMouse ? widget.shell.hoverSurface : "transparent"
          Row {
            anchors.left: parent.left
            anchors.leftMargin: widget.s2
            anchors.verticalCenter: parent.verticalCenter
            spacing: widget.s2
            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: widget.format(modelData, "ddd").toUpperCase()
              color: isToday ? Theme.accent : Theme.muted
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall
              font.weight: Font.DemiBold
              font.letterSpacing: 0.8
            }
            Rectangle {
              width: 30
              height: 30
              radius: 15
              color: isToday ? Theme.accent : "transparent"
              Text {
                id: dayNumber
                anchors.centerIn: parent
                text: Number(modelData.substring(8, 10))
                color: isToday ? Theme.background : Theme.text
                font.family: Theme.fontSans
                font.pixelSize: widget.textBody + 1
                font.weight: Font.DemiBold
              }
            }
          }
          MouseArea {
            id: headMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: widget.openDay(modelData)
          }
        }
      }
    }

    Item {
      visible: grid.lanes > 0
      Layout.fillWidth: true
      Layout.preferredHeight: grid.lanes > 0 ? grid.lanes * widget.laneHeight + widget.s2 : 0
      Text {
        width: grid.gutter - widget.s2
        y: 4
        horizontalAlignment: Text.AlignRight
        text: "all day"
        color: Theme.muted
        font.family: Theme.fontSans
        font.pixelSize: widget.textSmall - 1
      }
      Repeater {
        model: grid.strip
        delegate: Rectangle {
          id: chip
          required property string json
          readonly property var info: JSON.parse(json)
          x: grid.gutter + info.dayIndex * grid.columnWidth + 2
          y: info.lane * widget.laneHeight
          width: grid.columnWidth - 4
          height: widget.laneHeight - 2
          radius: 5
          color: info.more > 0 ? (chipMouse.containsMouse ? widget.shell.hoverSurface : "transparent")
            : widget.tint(info.color, chipMouse.containsMouse ? 0.32 : 0.2)
          Row {
            anchors.left: parent.left
            anchors.leftMargin: widget.s2
            anchors.right: parent.right
            anchors.rightMargin: widget.s1
            anchors.verticalCenter: parent.verticalCenter
            spacing: widget.s1 + 2
            Check {
              visible: chip.info.more === 0 && chip.info.task
              anchors.verticalCenter: parent.verticalCenter
              width: 12
              height: 12
              radius: 6
              item: chip.info.more === 0 && chip.info.json ? JSON.parse(chip.info.json) : ({})
            }
            Text {
              width: parent.width - (chip.info.task ? 18 : 0)
              text: chip.info.more > 0 ? "+" + chip.info.more + " more" : chip.info.title
              elide: Text.ElideRight
              color: chip.info.more > 0 ? widget.shell.secondaryText : (chip.info.completed ? Theme.muted : Theme.text)
              font.strikeout: Boolean(chip.info.completed)
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall
            }
          }
          MouseArea {
            id: chipMouse
            anchors.fill: parent
            anchors.leftMargin: chip.info.task ? 22 : 0
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.info.more > 0 ? widget.openDay(chip.info.day) : (grid.days.length > 1 ? widget.openDay(chip.info.day, chip.info.json) : widget.select(chip.info.json))
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      Layout.preferredHeight: 1
      color: widget.shell.hoverSurface
    }

    Flickable {
      id: flick
      Layout.fillWidth: true
      Layout.fillHeight: true
      contentWidth: width
      contentHeight: 24 * grid.hourHeight + widget.s2
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      onMovementStarted: grid.userScrolled = true
      ScrollBar.vertical: ScrollBar {}

      Repeater {
        model: 24
        delegate: Item {
          required property int index
          y: index * grid.hourHeight
          width: flick.width
          height: grid.hourHeight
          Rectangle {
            x: grid.gutter
            width: parent.width - grid.gutter
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
          }
          Text {
            // Hidden while the now label sits on it.
            visible: index > 0 && (grid.days.indexOf(widget.todayKey) < 0 || Math.abs(widget.nowMinute - index * 60) > 14)
            width: grid.gutter - widget.s2
            y: -7
            horizontalAlignment: Text.AlignRight
            text: String(index).padStart(2, "0") + ":00"
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall - 1
          }
        }
      }
      Repeater {
        model: grid.days.length > 1 ? grid.days.length : 0
        delegate: Rectangle {
          required property int index
          x: grid.gutter + index * grid.columnWidth
          width: 1
          height: flick.contentHeight
          color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
        }
      }
      // Press and drag selects a range in 15 min steps; a plain click picks
      // the hour there. Either way a small form asks for the title.
      MouseArea {
        id: slotMouse
        property int anchorMinute: 0
        property real pressY: 0
        property bool moved: false
        anchors.fill: parent
        anchors.leftMargin: grid.gutter
        cursorShape: Qt.CrossCursor
        preventStealing: true
        onPressed: mouse => {
          widget.closeEditor();
          slotMouse.pressY = mouse.y;
          slotMouse.moved = false;
          slotMouse.anchorMinute = Math.floor(mouse.y / grid.hourHeight * 4) * 15;
          grid.selDay = grid.dayAt(mouse.x + grid.gutter);
          grid.selStart = slotMouse.anchorMinute;
          grid.selEnd = slotMouse.anchorMinute + 15;
          grid.formOpen = false;
          grid.selecting = true;
        }
        onPositionChanged: mouse => {
          if (!grid.selecting) return;
          if (Math.abs(mouse.y - slotMouse.pressY) > 4) slotMouse.moved = true;
          if (!slotMouse.moved) return;
          const minute = grid.minuteAt(mouse.y, 15);
          grid.selStart = Math.min(slotMouse.anchorMinute, minute);
          grid.selEnd = Math.max(slotMouse.anchorMinute + 15, minute);
        }
        onReleased: {
          if (!grid.selecting) return;
          grid.selecting = false;
          if (!slotMouse.moved) {
            grid.selStart = Math.min(1380, Math.floor(slotMouse.pressY / grid.hourHeight * 2) * 30);
            grid.selEnd = grid.selStart + 60;
          }
          grid.formOpen = true;
        }
        onCanceled: grid.clearSlot()
      }
      Repeater {
        model: grid.blocks
        delegate: Rectangle {
          id: block
          required property string json
          readonly property var info: JSON.parse(json)
          readonly property real slot: (grid.columnWidth - 6) / info.columns
          readonly property bool selected: widget.editingKey === info.key
          readonly property bool tight: height < 36
          // While dragged the block shows where it will land, full width.
          property int dragDay: -1
          property int dragStart: 0
          property int dragEnd: 0
          readonly property bool dragging: dragDay >= 0
          x: grid.gutter + (dragging ? dragDay : info.dayIndex) * grid.columnWidth + 3 + (dragging ? 0 : info.column * slot)
          y: (dragging ? dragStart : info.start) / 60 * grid.hourHeight + 1
          width: dragging ? grid.columnWidth - 6 : slot - 2
          height: Math.max(dragging ? dragEnd - dragStart : info.end - info.start, widget.minBlockMinutes) / 60 * grid.hourHeight - 2
          z: dragging ? 8 : 0
          radius: 5
          clip: true
          color: widget.tint(info.color, blockMouse.containsMouse || selected ? 0.36 : 0.22)
          border.color: selected ? Theme.accent : "transparent"
          border.width: selected ? 1.5 : 0
          opacity: info.completed ? 0.55 : 1

          Rectangle {
            width: 3
            height: parent.height
            color: block.info.color
          }
          // Drag moves the event (to another day too, in Week); the bottom
          // edge changes its length. A plain click opens it as before.
          MouseArea {
            id: blockMouse
            property string mode: ""
            property real pressX: 0
            property real pressY: 0
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: block.info.movable
            cursorShape: mode === "move" ? Qt.ClosedHandCursor
              : (block.info.movable && containsMouse && mouseY > block.height - 8 ? Qt.SizeVerCursor : Qt.PointingHandCursor)
            onPressed: mouse => {
              const point = mapToItem(flick.contentItem, mouse.x, mouse.y);
              blockMouse.pressX = point.x;
              blockMouse.pressY = point.y;
              blockMouse.mode = block.info.movable && mouse.y > block.height - 8 ? "resize-armed" : "armed";
            }
            onPositionChanged: mouse => {
              if (!pressed || !block.info.movable || blockMouse.mode === "") return;
              const point = mapToItem(flick.contentItem, mouse.x, mouse.y);
              if (blockMouse.mode.endsWith("armed")) {
                if (Math.abs(point.x - blockMouse.pressX) + Math.abs(point.y - blockMouse.pressY) < 6) return;
                blockMouse.mode = blockMouse.mode === "resize-armed" ? "resize" : "move";
                grid.clearSlot();
              }
              if (blockMouse.mode === "resize") {
                block.dragDay = block.info.dayIndex;
                block.dragStart = block.info.start;
                block.dragEnd = Math.max(block.info.start + 15, grid.minuteAt(point.y, 15));
                return;
              }
              const length = block.info.end - block.info.start;
              const shift = Math.round((point.y - blockMouse.pressY) / grid.hourHeight * 4) * 15;
              block.dragDay = grid.days.length > 1 ? grid.dayAt(point.x) : block.info.dayIndex;
              block.dragStart = Math.max(0, Math.min(1440 - length, block.info.start + shift));
              block.dragEnd = block.dragStart + length;
            }
            onReleased: {
              const mode = blockMouse.mode;
              blockMouse.mode = "";
              if (mode === "move" || mode === "resize") {
                widget.moveEvent(JSON.parse(block.info.json), grid.days[block.dragDay], block.dragStart, block.dragEnd);
                block.dragDay = -1;
              } else if (mode !== "") {
                grid.days.length > 1 ? widget.openDay(block.info.day, block.info.json) : widget.select(block.info.json);
              }
            }
            onCanceled: {
              blockMouse.mode = "";
              block.dragDay = -1;
            }
          }
          Check {
            id: blockCheck
            visible: block.info.task
            x: widget.s2 + 2
            y: block.tight ? (block.height - height) / 2 : widget.s1 + 1
            width: 13
            height: 13
            radius: 6.5
            item: JSON.parse(block.info.json)
          }
          Column {
            x: widget.s2 + 2 + (block.info.task ? 18 : 0)
            y: block.tight ? (block.height - implicitHeight) / 2 : widget.s1
            width: parent.width - x - widget.s1
            spacing: 0
            Text {
              width: parent.width
              text: block.tight && block.info.time ? block.info.time.split(" ")[0] + "  " + block.info.title : block.info.title
              wrapMode: block.tight ? Text.NoWrap : Text.Wrap
              maximumLineCount: Math.max(1, Math.floor((block.height - 20) / 16))
              elide: Text.ElideRight
              color: Theme.text
              font.strikeout: block.info.completed
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall + (grid.days.length > 1 ? 0 : 1)
              font.weight: Font.Medium
            }
            Text {
              visible: block.dragging || (!block.tight && block.info.time.length > 0 && block.height >= 40)
              text: block.dragging ? widget.clock(block.dragStart) + " - " + widget.clock(block.dragEnd) : block.info.time
              color: widget.shell.secondaryText
              font.family: Theme.fontSans
              font.pixelSize: widget.textSmall - 1
            }
          }
        }
      }
      Rectangle {
        visible: grid.selDay >= 0
        x: grid.gutter + grid.selDay * grid.columnWidth + 3
        y: grid.selStart / 60 * grid.hourHeight + 1
        width: grid.columnWidth - 6
        height: Math.max(2, (grid.selEnd - grid.selStart) / 60 * grid.hourHeight - 2)
        z: 6
        radius: 5
        color: Theme.accentSoft
        border.color: Theme.accent
        border.width: 1.5
        Text {
          x: widget.s2
          y: widget.s1
          visible: parent.height > 16
          text: widget.clock(grid.selStart) + " - " + widget.clock(grid.selEnd)
          color: Theme.text
          font.family: Theme.fontSans
          font.pixelSize: widget.textSmall
          font.weight: Font.Medium
        }
      }
      Rectangle {
        id: slotForm
        property string calendarId: ""
        readonly property real below: grid.selEnd / 60 * grid.hourHeight + 6
        visible: grid.formOpen && grid.selDay >= 0
        width: Math.min(340, flick.width - grid.gutter - 8)
        height: slotColumn.implicitHeight + 2 * widget.s3
        x: Math.max(grid.gutter, Math.min(flick.width - width - 4, grid.gutter + grid.selDay * grid.columnWidth + 3))
        // Under the range, or above it when it would fall off the view.
        y: below + height <= flick.contentY + flick.height ? below
          : Math.max(flick.contentY + 4, grid.selStart / 60 * grid.hourHeight - height - 6)
        z: 10
        radius: 10
        color: Theme.surface
        border.color: Theme.border
        border.width: 1
        onVisibleChanged: {
          if (!visible) return;
          if (!widget.eventCalendars.some(cal => cal.id === slotForm.calendarId)) slotForm.calendarId = widget.defaultEventCalendar();
          slotTitle.forceActiveFocus();
        }
        MouseArea { anchors.fill: parent }
        ColumnLayout {
          id: slotColumn
          x: widget.s3
          y: widget.s3
          width: parent.width - 2 * widget.s3
          spacing: widget.s2
          Text {
            Layout.fillWidth: true
            text: grid.selDay >= 0 ? widget.format(grid.days[grid.selDay], "ddd d MMM") + "  ·  " + widget.clock(grid.selStart) + " - " + widget.clock(grid.selEnd) : ""
            color: widget.shell.secondaryText
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall
          }
          Field {
            id: slotTitle
            Layout.fillWidth: true
            placeholderText: "Event title"
            Keys.onReturnPressed: grid.saveSlot()
            Keys.onEnterPressed: grid.saveSlot()
            Keys.onEscapePressed: grid.clearSlot()
          }
          Flow {
            Layout.fillWidth: true
            visible: widget.eventCalendars.length > 1
            spacing: widget.s1
            Repeater {
              model: widget.eventCalendars
              delegate: Rectangle {
                required property var modelData
                readonly property bool chosen: modelData.id === slotForm.calendarId
                width: calendarRow.implicitWidth + 2 * widget.s2
                height: 26
                radius: 13
                color: chosen ? widget.tint(widget.calendarColor({calendarId: modelData.id}), 0.3) : (calendarMouse.containsMouse ? widget.shell.hoverSurface : "transparent")
                border.color: chosen ? widget.calendarColor({calendarId: modelData.id}) : Theme.border
                border.width: 1
                Row {
                  id: calendarRow
                  anchors.centerIn: parent
                  spacing: widget.s1 + 2
                  Dot {
                    anchors.verticalCenter: parent.verticalCenter
                    tint: widget.calendarColor({calendarId: modelData.id})
                  }
                  Text {
                    text: modelData.name
                    color: Theme.text
                    font.family: Theme.fontSans
                    font.pixelSize: widget.textSmall
                  }
                }
                MouseArea {
                  id: calendarMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: slotForm.calendarId = modelData.id
                }
              }
            }
          }
          RowLayout {
            Layout.fillWidth: true
            spacing: widget.s2
            Item { Layout.fillWidth: true }
            Button {
              label: "Cancel"
              quiet: true
              onClicked: grid.clearSlot()
            }
            Button {
              label: "Add"
              active: true
              enabledButton: slotTitle.text.trim().length > 0 && !widget.busy
              onClicked: grid.saveSlot()
            }
          }
        }
      }
      Item {
        readonly property int dayIndex: grid.days.indexOf(widget.todayKey)
        visible: dayIndex >= 0
        y: widget.nowMinute / 60 * grid.hourHeight
        width: flick.width
        Text {
          width: grid.gutter - widget.s2
          y: -8
          horizontalAlignment: Text.AlignRight
          text: widget.clock(widget.nowMinute)
          color: Theme.danger
          font.family: Theme.fontSans
          font.pixelSize: widget.textSmall - 1
          font.weight: Font.DemiBold
        }
        Rectangle {
          x: grid.gutter
          width: parent.width - grid.gutter
          height: 1
          color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
        }
        Rectangle {
          x: grid.gutter + Math.max(0, parent.dayIndex) * grid.columnWidth
          width: grid.columnWidth
          height: 2
          y: -0.5
          color: Theme.danger
        }
        Rectangle {
          x: grid.gutter + Math.max(0, parent.dayIndex) * grid.columnWidth - 4
          y: -4
          width: 9
          height: 9
          radius: 4.5
          color: Theme.danger
        }
      }
    }
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: widget.s4

    RowLayout {
      Layout.fillWidth: true
      spacing: widget.s2

      Row {
        spacing: 2
        Repeater {
          model: [{id: "today", label: "Today"}, {id: "week", label: "Week"}, {id: "month", label: "Month"}, {id: "lists", label: "Lists"}]
          delegate: Button {
            required property var modelData
            label: modelData.label
            active: widget.tab === modelData.id
            quiet: true
            onClicked: shell.calendarTab = modelData.id
          }
        }
      }
      Item { Layout.preferredWidth: widget.s4 }
      Button { visible: widget.tab !== "lists"; label: "‹"; quiet: true; onClicked: widget.step(-1) }
      Button { visible: widget.tab !== "lists"; label: "›"; quiet: true; onClicked: widget.step(1) }
      Label {
        Layout.leftMargin: widget.s2
        text: widget.periodLabel()
        font.pixelSize: widget.textHeading
        font.weight: Font.DemiBold
      }
      Button {
        visible: widget.day !== widget.todayKey && widget.tab !== "lists"
        Layout.leftMargin: widget.s2
        label: "Back to today"
        quiet: true
        onClicked: shell.selectCalendarDate(widget.todayKey, true)
      }
      Item { Layout.fillWidth: true }
      Button {
        label: "Undo"
        quiet: true
        enabledButton: shell.calendarCanUndo && !widget.busy
        onClicked: shell.undoCalendarChange()
      }
      Button { label: "×"; quiet: true; onClicked: shell.closeWidget() }
    }

    Text {
      visible: text.length > 0
      Layout.fillWidth: true
      text: shell.calendarStatusText()
      color: shell.calendarStale ? Theme.warning : Theme.danger
      font.family: Theme.fontSans
      font.pixelSize: widget.textMeta
      wrapMode: Text.Wrap
    }

    ColumnLayout {
      Layout.fillWidth: true
      Layout.maximumWidth: 860
      spacing: widget.s1

      Field {
        id: quickField
        Layout.fillWidth: true
        implicitHeight: 44
        font.pixelSize: widget.textBody
        text: shell.calendarQuickDraft
        placeholderText: "Add: jutro 15:00 kolos PP #tasks   ·   pt 20:00-21:00 wspinaczka   ·   n: note"
        onTextChanged: if (shell.calendarQuickDraft !== text) shell.calendarQuickDraft = text
        Keys.onReturnPressed: widget.submitQuick()
        Keys.onEnterPressed: widget.submitQuick()
        Keys.onPressed: event => widget.handleKey(event)
      }
      // Always takes one line, so typing never moves the grid below.
      Text {
        Layout.fillWidth: true
        Layout.leftMargin: widget.s3
        Layout.preferredHeight: 18
        text: {
          if (shell.calendarQuickDraft.trim().length === 0) return shell.calendarQuickNotice ? "Added: " + shell.calendarQuickNotice
            : (widget.tab === "lists" ? "Tip: #list adds to a list, e.g. kupić płyn #dom" : "Tip: drag in the grid to add an event there, drag an event to move it");
          if (widget.needsTitle) return "Type a title, then Enter to save";
          if (widget.previewError) return widget.previewError;
          const warnings = widget.preview && widget.preview.warnings.length > 0 ? "   ·   " + widget.preview.warnings.join("   ·   ") : "";
          return widget.preview ? widget.preview.preview + warnings + "   ·   Enter to save" : "";
        }
        color: widget.showError ? Theme.danger
          : (widget.preview && widget.preview.warnings.length > 0 && shell.calendarQuickDraft.trim().length > 0 ? Theme.warning
          : (shell.calendarQuickDraft.trim().length === 0 && !shell.calendarQuickNotice ? Theme.muted : widget.shell.secondaryText))
        font.family: Theme.fontSans
        font.pixelSize: widget.textMeta
        elide: Text.ElideRight
      }
    }

    RowLayout {
      visible: widget.tab === "today"
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: widget.s6

      HourGrid {
        Layout.fillWidth: true
        Layout.fillHeight: true
        days: [widget.day]
        blocks: todayBlocks
        strip: todayStrip
        lanes: widget.todayLanes
      }

      ScrollView {
        id: sideScroll
        Layout.preferredWidth: widget.sideWidth
        Layout.fillHeight: true
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
          width: sideScroll.availableWidth
          spacing: 2

          Loader {
            Layout.fillWidth: true
            Layout.bottomMargin: widget.s2
            active: widget.selectedJson.length > 0 && widget.editingKey.length > 0
            visible: active
            sourceComponent: Rectangle {
              implicitHeight: selectedRow.implicitHeight + 2
              radius: 10
              color: "transparent"
              border.color: Theme.accent
              border.width: 1
              ItemRow {
                id: selectedRow
                x: 1
                y: 1
                width: parent.width - 2
                json: widget.selectedJson
              }
            }
          }

          Section {
            visible: widget.overdueCount > 0
            Layout.topMargin: 0
            text: "OVERDUE  " + widget.overdueCount
            color: Theme.danger
          }
          Repeater {
            model: overdueModel
            delegate: ItemRow { overdue: true }
          }

          Section {
            visible: tasksModel.count > 0
            Layout.topMargin: widget.overdueCount > 0 ? widget.s6 : 0
            text: "TASKS  " + tasksModel.count
          }
          Repeater {
            model: tasksModel
            delegate: ItemRow {}
          }

          Section {
            visible: notesModel.count > 0
            text: "NOTES"
          }
          Repeater {
            model: notesModel
            delegate: ItemRow {}
          }

          Section {
            Layout.topMargin: widget.overdueCount > 0 || tasksModel.count > 0 || notesModel.count > 0 ? widget.s6 : 0
            text: "NO DATE  " + widget.undatedCount + "   " + (widget.undatedOpen ? "▾" : "▸")
            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: widget.undatedOpen = !widget.undatedOpen
            }
          }
          Repeater {
            model: undatedModel
            delegate: ItemRow {}
          }
          Item { Layout.preferredHeight: widget.s6 }
        }
      }
    }

    HourGrid {
      visible: widget.tab === "week"
      Layout.fillWidth: true
      Layout.fillHeight: true
      days: widget.weekDays
      blocks: weekBlocks
      strip: weekStrip
      lanes: widget.weekLanes
      headers: true
    }

    RowLayout {
      visible: widget.tab === "lists"
      Layout.fillWidth: true
      Layout.fillHeight: true
      spacing: widget.s6

      ScrollView {
        Layout.preferredWidth: 260
        Layout.fillHeight: true
        contentWidth: availableWidth
        clip: true

        ColumnLayout {
          width: parent.width
          spacing: 2
          Repeater {
            model: listsModel
            delegate: Rectangle {
              id: listRow
              required property string json
              readonly property var list: JSON.parse(json)
              readonly property bool current: widget.listId === list.id && widget.listQuery.trim().length === 0
              Layout.fillWidth: true
              implicitHeight: 36
              radius: 8
              color: current ? widget.shell.hoverSurface : (listMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.03) : "transparent")
              Dot {
                visible: listRow.list.id.length > 0
                x: widget.s3
                anchors.verticalCenter: parent.verticalCenter
                tint: widget.calendarColor({calendarId: listRow.list.id})
                ring: true
              }
              Text {
                x: widget.s3 + 16
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 40
                text: listRow.list.name + (listRow.list.readOnly && listRow.list.id ? "  (read-only)" : "")
                elide: Text.ElideRight
                color: listRow.current ? Theme.text : widget.shell.secondaryText
                font.family: Theme.fontSans
                font.pixelSize: widget.textBody - 1
                font.weight: listRow.current ? Font.DemiBold : Font.Normal
              }
              Text {
                anchors.right: parent.right
                anchors.rightMargin: widget.s3
                anchors.verticalCenter: parent.verticalCenter
                text: listRow.list.count
                color: Theme.muted
                font.family: Theme.fontSans
                font.pixelSize: widget.textMeta
              }
              MouseArea {
                id: listMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  listSearch.text = "";
                  widget.listId = listRow.list.id;
                  widget.editingKey = "";
                }
              }
            }
          }
        }
      }

      ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.maximumWidth: 860
        spacing: widget.s3

        Field {
          id: listSearch
          Layout.fillWidth: true
          placeholderText: "Search tasks in all lists"
          onTextChanged: widget.listQuery = text
          Keys.onEscapePressed: event => {
            if (text.length > 0) { text = ""; event.accepted = true; }
            else event.accepted = false;
          }
          Keys.onPressed: event => widget.handleKey(event)
        }
        Field {
          id: listAdd
          readonly property var current: shell.calendarTaskLists.find(list => list.id === widget.listId)
          visible: widget.listQuery.trim().length === 0 && Boolean(current) && !current.readOnly
          Layout.fillWidth: true
          placeholderText: current ? "Add to " + current.name + ", Enter to save" : ""
          Keys.onReturnPressed: if (widget.addToList(text)) text = ""
          Keys.onEnterPressed: if (widget.addToList(text)) text = ""
          Keys.onPressed: event => widget.handleKey(event)
        }
        Text {
          Layout.leftMargin: widget.s2
          text: widget.listQuery.trim().length > 0
            ? listOpenModel.count + widget.listDoneCount + " found in all lists"
            : (widget.listId ? "" : "Pick a list on the left to add tasks to it")
          visible: text.length > 0
          color: Theme.muted
          font.family: Theme.fontSans
          font.pixelSize: widget.textMeta
        }

        ScrollView {
          Layout.fillWidth: true
          Layout.fillHeight: true
          contentWidth: availableWidth
          clip: true

          ColumnLayout {
            width: parent.width
            spacing: 2
            Repeater {
              model: listOpenModel
              delegate: ItemRow { showDate: true }
            }
            Text {
              visible: listOpenModel.count === 0
              Layout.leftMargin: widget.s2
              Layout.topMargin: widget.s2
              text: widget.listQuery.trim().length > 0 ? "No open task matches" : "Nothing to do here"
              color: Theme.muted
              font.family: Theme.fontSans
              font.pixelSize: widget.textBody - 1
            }
            Section {
              visible: widget.listDoneCount > 0
              text: "COMPLETED  " + widget.listDoneCount + "   " + (widget.listDoneOpen ? "▾" : "▸")
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: widget.listDoneOpen = !widget.listDoneOpen
              }
            }
            Repeater {
              model: listDoneModel
              delegate: ItemRow { showDate: true }
            }
            Item { Layout.preferredHeight: widget.s6 }
          }
        }
      }
    }

    ColumnLayout {
      visible: widget.tab === "month"
      Layout.fillHeight: true
      Layout.fillWidth: true
      spacing: widget.s2

      RowLayout {
        Layout.fillWidth: true
        spacing: 0
        Repeater {
          model: ["MON", "TUE", "WED", "THU", "FRI", "SAT", "SUN"]
          delegate: Text {
            required property string modelData
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            leftPadding: widget.s2
            text: modelData
            color: Theme.muted
            font.family: Theme.fontSans
            font.pixelSize: widget.textSmall
            font.weight: Font.DemiBold
            font.letterSpacing: 0.8
          }
        }
      }

      Rectangle {
        Layout.fillHeight: true
        Layout.fillWidth: true
        color: widget.shell.hoverSurface
        radius: 8
        clip: true

        GridLayout {
          anchors.fill: parent
          columns: 7
          rowSpacing: 1
          columnSpacing: 1

          Repeater {
            model: monthModel
            delegate: Rectangle {
              id: cell
              required property string json
              readonly property var info: JSON.parse(json)
              Layout.fillWidth: true
              Layout.fillHeight: true
              Layout.preferredWidth: 1
              Layout.preferredHeight: 1
              color: cellMouse.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
                : (cell.info.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) : Theme.background)

              MouseArea {
                id: cellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: widget.openDay(cell.info.key)
              }
              ColumnLayout {
                anchors.fill: parent
                anchors.margins: widget.s2
                spacing: 2
                opacity: cell.info.inMonth ? 1 : 0.45

                Rectangle {
                  Layout.preferredWidth: 26
                  Layout.preferredHeight: 26
                  radius: 13
                  color: cell.info.today ? Theme.accent : "transparent"
                  Text {
                    anchors.centerIn: parent
                    text: cell.info.number
                    color: cell.info.today ? Theme.background : Theme.text
                    font.family: Theme.fontSans
                    font.pixelSize: widget.textMeta
                    font.weight: cell.info.today ? Font.DemiBold : Font.Normal
                  }
                }
                Repeater {
                  model: cell.info.items
                  delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: widget.s1 + 2
                    Dot {
                      tint: modelData.color
                      ring: modelData.task
                    }
                    Text {
                      Layout.fillWidth: true
                      text: (modelData.time ? modelData.time + "  " : "") + modelData.title
                      elide: Text.ElideRight
                      color: modelData.completed ? Theme.muted : Theme.text
                      font.strikeout: modelData.completed
                      font.family: Theme.fontSans
                      font.pixelSize: widget.textSmall
                    }
                  }
                }
                Text {
                  visible: cell.info.more > 0
                  text: "+" + cell.info.more + " more"
                  color: widget.shell.secondaryText
                  font.family: Theme.fontSans
                  font.pixelSize: widget.textSmall
                }
                Item { Layout.fillHeight: true }
              }
            }
          }
        }
      }
    }
  }
}
