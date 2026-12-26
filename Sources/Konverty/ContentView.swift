import SwiftUI
import PDFKit
import AppKit

func stock(_ day: Int, _ night: Int) -> Color {
    Color(nsColor: NSColor(name: nil) { appearance in
        let rgb = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day
        return NSColor(srgbRed: CGFloat(rgb >> 16)/255, green: CGFloat((rgb >> 8)&255)/255, blue: CGFloat(rgb&255)/255, alpha: 1)
    })
}
let accent = stock(0x274F72, 0xA7CAE3)
private let seal = Color(red: 0.69, green: 0.24, blue: 0.19)
private struct AirBorder: View {
    var body: some View {
        Canvas { ctx, size in
            for i in -1...Int(size.width/24) {
                let x = CGFloat(i)*24
                var mark = Path()
                mark.move(to: CGPoint(x:x,y:6))
                mark.addLine(to: CGPoint(x:x+5,y:0))
                mark.addLine(to: CGPoint(x:x+17,y:0))
                mark.addLine(to: CGPoint(x:x+12,y:6))
                mark.closeSubpath()
                ctx.fill(mark, with: .color(i.isMultiple(of:2) ? accent : seal))
            }
        }.frame(height:6).clipped().accessibilityHidden(true)
    }
}

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var tracking: TrackingStore
    @EnvironmentObject var sent: SentLettersStore
    @State private var confirmClearHistory = false
    @State private var mode: Mode = .labels
    @State private var addTrackRequest: AddTrackRequest?
    @State private var pendingHistoryDelete: HistoryDeleteRequest?

    enum Mode { case labels, mail }

    struct AddTrackRequest: Identifiable {
        let id = UUID()
        let sender: Contact
        let recipient: Contact
        let label: HistoryEntry?
        let existingLetterID: String?
        let replacingBarcode: String?
    }

    struct HistoryDeleteRequest: Identifiable {
        let id = UUID()
        let entry: HistoryEntry
        let letter: SentLetter?
        let isOrphan: Bool
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 380)
                .background(stock(0xFAF5E9, 0x292624))
            Divider()
            stage
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(stock(0xE7E2D7, 0x1C1D20))
        }
        .sheet(item: $model.editor) { state in
            EditorSheet(state: state)
                .environmentObject(model)
        }
        .confirmationDialog(
            "Удалить запись из истории отправок?",
            isPresented: Binding(
                get: { pendingHistoryDelete != nil },
                set: { if !$0 { pendingHistoryDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Удалить", role: .destructive) {
                if let req = pendingHistoryDelete { deleteHistoryRecord(req) }
                pendingHistoryDelete = nil
            }
            Button("Отмена", role: .cancel) { pendingHistoryDelete = nil }
        } message: {
            Text(historyDeleteMessage)
        }
        .alert("Сообщение", isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.alertMessage = nil }
        } message: {
            Text(model.alertMessage ?? "")
        }
        .sheet(item: $addTrackRequest) { req in
            AddTrackSheet(sender: req.sender,
                          recipient: req.recipient,
                          label: req.label,
                          existingLetterID: req.existingLetterID,
                          existingBarcode: req.replacingBarcode) { letter in
                if let old = req.replacingBarcode, old != letter.barcode {
                    tracking.replaceBarcode(from: old, to: letter.barcode)
                } else {
                    tracking.add(letter.barcode)
                }
                tracking.selectedBarcode = letter.barcode
                sent.select(letter.id)
                mode = .mail
            }
            .environmentObject(sent)
            .environmentObject(tracking)
        }
    }

    private func sentLetter(for entry: HistoryEntry) -> SentLetter? {
        let pair = sent.letters.filter {
            $0.sender.id == entry.sender.id && $0.recipient.id == entry.recipient.id
        }
        return pair.first { !$0.barcode.isEmpty } ?? pair.first
    }

    private func requestAttach(for entry: HistoryEntry, letter: SentLetter?) {
        addTrackRequest = AddTrackRequest(
            sender: entry.sender,
            recipient: entry.recipient,
            label: entry,
            existingLetterID: letter?.id,
            replacingBarcode: letter.flatMap { $0.barcode.isEmpty ? nil : $0.barcode }
        )
    }

    private var historyDeleteMessage: String {
        guard let req = pendingHistoryDelete else { return "" }
        if let letter = req.letter {
            return letter.barcode.isEmpty
                ? "Запись истории и сохранённое письмо будут удалены."
                : "Запись истории, письмо и трек-номер \(letter.barcode) будут удалены из «Отслеживания писем»."
        }
        return "Запись о прошлой отправке будет удалена. Контакты останутся на месте."
    }

    private func deleteHistoryRecord(_ req: HistoryDeleteRequest) {
        if req.isOrphan {
            if let letter = req.letter { sent.remove(letter.id) }
            return
        }
        model.deleteHistoryEntry(req.entry.id)
        if let letter = req.letter {
            let pairLetters = sent.letters.filter {
                $0.sender.id == letter.sender.id && $0.recipient.id == letter.recipient.id
                    && ($0.id == letter.id || $0.barcode.isEmpty)
            }
            for l in pairLetters {
                if !l.barcode.isEmpty { tracking.remove(l.barcode) }
                sent.remove(l.id)
            }
        }
    }

    private func clearHistory() {
        model.clearHistory()
        for l in sent.letters where l.barcode.isEmpty {
            sent.remove(l.id)
        }
    }

    private func saveCurrentToSent() {
        guard let s = model.selectedSender, let r = model.selectedRecipient else { return }
        let letter = sent.save(sender: s, recipient: r, label: model.lastShipment(for: s, recipient: r))
        sent.select(letter.id)
        model.recordSaved()
    }


    private var sidebar: some View {
        VStack(spacing: 0) {
            AirBorder()
            HStack(spacing: 10) {
                    Image(systemName: "airplane").rotationEffect(.degrees(-20)).foregroundStyle(seal)
                    Text("Авиапочта").font(.custom("Georgia-Bold", size: 25)).foregroundStyle(accent)
                    Spacer()
                    Text("PAR AVION").font(.system(size: 10, weight: .bold, design: .monospaced)).tracking(1.2)
                        .padding(5).overlay(Rectangle().stroke(lineWidth: 1)).foregroundStyle(accent).rotationEffect(.degrees(-5))
                }
            .padding(.horizontal, 20).padding(.top, 10)
            Picker("", selection: $mode) {
                Text("Наклейки").tag(Mode.labels)
                Text("Отслеживание писем").tag(Mode.mail)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 8)
            Divider()
            switch mode {
            case .labels:
                labelsSidebar
            case .mail:
                MailSidebar()
            }
        }
    }

    private var labelsSidebar: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Почта России · конверт А4, альбомный (297 × 210 мм)")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                HStack(spacing: 8) {
                    Button {
                        model.exportBackup()
                    } label: {
                        Label("Экспорт…", systemImage: "square.and.arrow.up")
                    }
                    .controlSize(.small)
                    .help("Сохранить контакты и историю в один файл — по умолчанию в iCloud Drive → «Авиапочта» (⌥⌘E)")

                    Button {
                        model.importBackup()
                    } label: {
                        Label("Импорт…", systemImage: "square.and.arrow.down")
                    }
                    .controlSize(.small)
                    .help("Добавить контакты и историю из файла экспорта — по умолчанию откроется iCloud Drive → «Авиапочта» (⌥⌘I)")
                    Spacer()
                }
                .padding(.top, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    contactPickerSection(kind: .sender)
                    contactPickerSection(kind: .recipient)
                    Divider()
                    historySection
                }
                .padding(.horizontal, 18)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }

            Divider()
            HStack(spacing: 6) {
                Image(systemName: "internaldrive")
                    .font(.system(size: 10))
                Text("Контакты — локально на Mac")
                    .font(.system(size: 10.5))
                Spacer()
                Button("Показать файл") { model.revealContactsFile() }
                    .buttonStyle(.link)
                    .font(.system(size: 10.5))
            }
            .foregroundColor(.secondary)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .confirmationDialog("Очистить историю отправок?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
            Button("Очистить", role: .destructive) { clearHistory() }
            Button("Отмена", role: .cancel) {}
        } message: {
            Text("Записи о прошлых отправках и сохранённые письма без трек-номера будут удалены. Отслеживаемые письма и контакты останутся на месте.")
        }
    }


    private func contactPickerSection(kind: ContactKind) -> some View {
        let items = kind == .sender ? model.senders : model.recipients
        let selection: Binding<String?> = kind == .sender ? $model.selectedSenderID : $model.selectedRecipientID
        let selected: Contact? = kind == .sender ? model.selectedSender : model.selectedRecipient

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Text(kind == .sender ? "Отправитель" : "Получатель")
                    .font(.custom("Georgia-Bold", size: 16))
                    .foregroundColor(.secondary)
                    .kerning(0.6)
                Spacer()
                MiniIconButton(system: "plus", help: kind == .sender ? "Добавить отправителя (⌘N)" : "Добавить получателя (⇧⌘N)") {
                    model.beginAdd(kind: kind)
                }
                MiniIconButton(system: "pencil", help: "Изменить выбранного", disabled: selected == nil) {
                    if let c = selected { model.beginEdit(kind: kind, contact: c) }
                }
                MiniIconButton(system: "trash", help: "Удалить выбранного", disabled: selected == nil) {
                    if let c = selected { model.delete(kind: kind, contact: c) }
                }
            }

            if items.isEmpty {
                Button {
                    model.beginAdd(kind: kind)
                } label: {
                    Text(kind == .sender ? "Добавить отправителя…" : "Добавить получателя…")
                        .font(.system(size: 12))
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 9)
                                .strokeBorder(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundColor(accent)
            } else {
                ContactPickerField(
                    items: items,
                    selection: selection,
                    helpText: kind == .sender
                        ? "Выберите отправителя из списка (с поиском)"
                        : "Выберите получателя из списка (с поиском)"
                )

                if let c = selected {
                    HStack(alignment: .top, spacing: 6) {
                        if !c.index.isEmpty {
                            Text(c.index)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(RoundedRectangle(cornerRadius: 4).fill(accent.opacity(0.12)))
                                .foregroundColor(accent)
                        }
                        if !c.address.isEmpty {
                            Text(c.address.replacingOccurrences(of: "\n", with: ", "))
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 2)
                }
            }
        }
    }


    private var historySection: some View {
        let orphans = sent.letters.filter { l in
            l.barcode.isEmpty && !model.history.contains {
                $0.sender.id == l.sender.id && $0.recipient.id == l.recipient.id
            }
        }
        let isEmpty = model.history.isEmpty && orphans.isEmpty
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("История отправок")
                    .font(.custom("Georgia-Bold", size: 16))
                    .foregroundColor(.secondary)
                    .kerning(0.6)
                Spacer()
                if !model.history.isEmpty {
                    Button("Очистить") { confirmClearHistory = true }
                        .buttonStyle(.link)
                        .font(.system(size: 10.5))
                }
            }
            if isEmpty {
                Text("Здесь появятся отправки после печати, сохранения PDF или кнопки «Сохранить в отправленных». Нажмите на запись, чтобы вернуться к ней, а трек-номер привяжите кнопкой в строке.")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.secondary.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    )
            } else {
                VStack(spacing: 6) {
                    ForEach(orphans) { letter in
                        let entry = HistoryEntry(date: letter.createdAt, action: .saved,
                                                 sender: letter.sender, recipient: letter.recipient)
                        HistoryRow(
                            entry: entry,
                            isCurrent: model.selectedSenderID == entry.sender.id
                                && model.selectedRecipientID == entry.recipient.id,
                            trackedBarcode: nil,
                            onRepeat: { model.repeatHistory(entry) },
                            onAttachTrack: { requestAttach(for: entry, letter: letter) },
                            onDelete: {
                                pendingHistoryDelete = HistoryDeleteRequest(entry: entry, letter: letter, isOrphan: true)
                            }
                        )
                    }
                    ForEach(model.history) { entry in
                        let letter = sentLetter(for: entry)
                        HistoryRow(
                            entry: entry,
                            isCurrent: model.selectedSenderID == entry.sender.id
                                && model.selectedRecipientID == entry.recipient.id,
                            trackedBarcode: letter.flatMap { $0.barcode.isEmpty ? nil : $0.barcode },
                            onRepeat: { model.repeatHistory(entry) },
                            onAttachTrack: { requestAttach(for: entry, letter: letter) },
                            onDelete: {
                                pendingHistoryDelete = HistoryDeleteRequest(entry: entry, letter: letter, isOrphan: false)
                            }
                        )
                    }
                }
            }
        }
    }


    private var stage: some View {
        Group {
            switch mode {
            case .labels:
                labelsStage
            case .mail:
                if let letter = sent.selected, !letter.barcode.isEmpty {
                    SentStage()
                } else {
                    TrackingStage()
                }
            }
        }
    }

    private var labelsStage: some View {
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(stageSummary)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer()
                Text("Альбомный лист 297 × 210 · печать 100%")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)

            ZStack {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.white)
                    .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 2)
                if model.pdfData != nil {
                    PDFPreview(data: model.pdfData) { view in
                        model.pdfView = view
                    }
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "envelope")
                            .font(.system(size: 34, weight: .light))
                            .foregroundColor(.secondary)
                        Text("Выберите отправителя и получателя")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                    }
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 8)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        saveCurrentToSent()
                    } label: {
                        Label("Сохранить в отправленных", systemImage: "tray.and.arrow.down")
                    }
                    .controlSize(.regular)
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(model.selectedSender == nil || model.selectedRecipient == nil)
                    .help("Сохранить письмо в «Историю отправок» — трек-номер можно привязать позже")

                    Spacer(minLength: 0)

                    Button {
                        model.savePDF()
                    } label: {
                        Text("Сохранить PDF…")
                            .frame(minWidth: 108)
                    }
                    .controlSize(.regular)
                    .disabled(model.pdfData == nil)
                    .help("Сохранить PDF-файл (⌘S)")

                    Button {
                        model.printLabel()
                    } label: {
                        Text("Печать…")
                            .frame(minWidth: 84)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(seal)
                    .controlSize(.regular)
                    .disabled(model.pdfData == nil)
                    .help("Печать на принтере (⌘P)")
                }
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
            .padding(.top, 4)
        }
    }

    private var stageSummary: String {
        guard let s = model.selectedSender, let r = model.selectedRecipient else {
            return "Выберите отправителя и получателя"
        }
        return "От: \(s.name)  →  Кому: \(r.name)"
    }
}


struct MiniIconButton: View {
    let system: String
    let help: String
    var disabled: Bool = false
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 11, weight: .semibold))
                .frame(width: 24, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(disabled ? Color.secondary.opacity(0.35) : (hovered ? accent : .secondary))
        .disabled(disabled)
        .onHover { hovered = $0 }
        .help(help)
        .accessibilityLabel(Text(help))
    }
}


struct HistoryRow: View {
    let entry: HistoryEntry
    let isCurrent: Bool
    let trackedBarcode: String?
    let onRepeat: () -> Void
    let onAttachTrack: () -> Void
    let onDelete: () -> Void

    @State private var hovered = false

    private var hasTrack: Bool { trackedBarcode?.isEmpty == false }
    private var trackButtonTitle: String {
        hasTrack ? "Редактировать трек-номер" : "Привязать трек-номер"
    }
    private var trackButtonHelp: String {
        hasTrack ? "Изменить трек-номер письма" : "Привязать трек-номер с квитанции к этой наклейке"
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.dateFormat = "dd.MM, HH:mm"
        return f
    }()

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Image(systemName: entry.action.icon)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text("Кому: \(entry.recipient.name)")
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("От: \(entry.sender.name)")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Text("\(Self.dateFormatter.string(from: entry.date)) · \(entry.action.title)")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                Button(action: onAttachTrack) {
                    HStack(spacing: 3) {
                        Image(systemName: hasTrack ? "pencil" : "number")
                            .font(.system(size: 9, weight: .semibold))
                        Text(trackButtonTitle)
                            .font(.system(size: 10, weight: .medium))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .foregroundColor(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(RoundedRectangle(cornerRadius: 5).fill(accent.opacity(0.12)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(trackButtonHelp)
                .padding(.top, 2)
            }
            Spacer(minLength: 4)
            Button(action: onDelete) {
                Image(systemName: "trash")
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: 26, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundColor(hovered ? Color.red.opacity(0.85) : .secondary)
            .help("Удалить запись из истории отправок")
            .accessibilityLabel(Text("Удалить запись из истории отправок"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isCurrent ? accent.opacity(0.8) : Color.secondary.opacity(hovered ? 0.45 : 0.2),
                              lineWidth: isCurrent ? 1.3 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture { onRepeat() }
        .onHover { hovered = $0 }
        .help("Нажмите, чтобы повторить отправку с этой парой «отправитель → получатель»")
        .contextMenu {
            Button("Повторить отправку") { onRepeat() }
            Button("\(trackButtonTitle)…") { onAttachTrack() }
            Button(role: .destructive) { onDelete() } label: { Text("Удалить из истории") }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Отправка: \(entry.recipient.name), от \(entry.sender.name)"))
    }
}


struct PDFPreview: NSViewRepresentable {
    let data: Data?
    let onMake: (PDFView) -> Void

    final class Coordinator {
        var lastData: Data?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePage
        v.displayDirection = .horizontal
        v.backgroundColor = NSColor(calibratedWhite: 0.93, alpha: 1)
        v.pageShadowsEnabled = true
        v.displaysPageBreaks = false
        DispatchQueue.main.async { onMake(v) }
        return v
    }

    func updateNSView(_ view: PDFView, context: Context) {
        if context.coordinator.lastData != data {
            context.coordinator.lastData = data
            if let d = data, let doc = PDFDocument(data: d) {
                view.document = doc
                view.autoScales = true
            } else {
                view.document = nil
            }
        }
    }
}


struct EditorSheet: View {
    let state: EditorState
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var name: String
    @State private var index: String
    @State private var city: String
    @State private var street: String
    @State private var unit: String
    @State private var errorText: String = ""
    @State private var lookup: LookupState = .idle
    @State private var lookupTask: Task<Void, Never>?

    enum LookupState: Equatable {
        case idle, loading, found, notFound
    }

    init(state: EditorState) {
        self.state = state
        let c = state.contact
        _name = State(initialValue: c?.name ?? "")
        _index = State(initialValue: c?.index ?? "")
        _city = State(initialValue: c?.city ?? "")
        _street = State(initialValue: c?.street ?? "")
        _unit = State(initialValue: c?.unit ?? "")
    }

    private var isEdit: Bool { state.contact != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title)
                .font(.system(size: 16, weight: .semibold))

            VStack(alignment: .leading, spacing: 5) {
                Text(state.kind.nameLabel)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextField("Название или ФИО", text: $name)
                    .textFieldStyle(.roundedBorder)
            }

            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Индекс")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField("000000", text: $index)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, design: .monospaced))
                        .frame(width: 120)
                }
                VStack(alignment: .leading, spacing: 5) {
                    Text("Город")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField("г. Демо", text: $city)
                        .textFieldStyle(.roundedBorder)
                    lookupStatusView
                        .frame(height: lookup == .idle ? 0 : 15, alignment: .leading)
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(state.kind.addressLabel)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                    .kerning(0.4)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Улица, дом")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextField("ул. Примерная, д. 1", text: $street)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Квартира / офис")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextField("кв. 1", text: $unit)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 220)
            }

            if !errorText.isEmpty {
                Text(errorText)
                    .font(.system(size: 12))
                    .foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Отмена") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Сохранить") { submit() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 500)
        .onChange(of: index) { _, newValue in
            handleIndexChange(newValue)
        }
        .onDisappear {
            lookupTask?.cancel()
        }
    }

    @ViewBuilder
    private var lookupStatusView: some View {
        switch lookup {
        case .idle:
            Color.clear
        case .loading:
            HStack(spacing: 5) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.65)
                    .frame(width: 12, height: 12)
                Text("Определяю город по индексу…")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }
        case .found:
            Text("Город определён по индексу")
                .font(.system(size: 10.5))
                .foregroundColor(.green)
        case .notFound:
            Text("Индекс не найден в базе — впишите город вручную")
                .font(.system(size: 10.5))
                .foregroundColor(.orange)
        }
    }

    private var title: String {
        if isEdit {
            return state.kind == .sender ? "Редактировать отправителя" : "Редактировать получателя"
        }
        return state.kind == .sender ? "Новый отправитель" : "Новый получатель"
    }

    private func handleIndexChange(_ newValue: String) {
        let digits = String(newValue.filter { $0.isNumber }.prefix(6))
        if digits != newValue {
            index = digits
            return
        }
        lookupTask?.cancel()
        guard digits.count == 6 else {
            lookup = .idle
            return
        }
        lookup = .loading
        let requested = digits
        let cityAtStart = city
        lookupTask = Task { @MainActor in
            let result = await CityLookup.city(for: requested)
            guard !Task.isCancelled, index == requested else { return }
            if let found = result {
                if city == cityAtStart || city.trimmingCharacters(in: .whitespaces).isEmpty {
                    city = found
                }
                lookup = .found
            } else {
                lookup = .notFound
            }
        }
    }

    private func submit() {
        do {
            try model.saveContact(kind: state.kind, existing: state.contact,
                                  name: name, index: index, city: city, street: street, unit: unit)
            dismiss()
        } catch {
            errorText = error.localizedDescription
        }
    }
}
