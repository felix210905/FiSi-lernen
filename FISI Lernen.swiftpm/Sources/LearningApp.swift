import SwiftUI
import Foundation

struct Course: Codable, Identifiable {
    let id: Int
    let title: String
    let sections: [Lesson]
    var questions: [Question] { sections.flatMap { $0.questions } }
}
struct Lesson: Codable, Identifiable {
    let id: Int
    let title: String
    let text: String
    let questions: [Question]
    let math: [MathQuestion]
}
struct Choice: Codable, Identifiable {
    let id: String
    let label: String
}
struct Question: Codable, Identifiable {
    let id: Int
    let points: Int
    let kind: String
    let prompt: String
    let options: [Choice]
    let items: [String]
    let answers: [String]
    let solution: String
}
struct MathQuestion: Codable, Identifiable {
    let id: Int
    let prompt: String
    let answer: Int
}
struct Response: Codable {
    var values: [String] = []
    var checked = false
    var points: Int? = nil
    var manual = false
}

final class LearningStore: ObservableObject {
    @Published private(set) var courses: [Course] = []
    @Published private(set) var responses: [String: Response] = [:]
    @Published private(set) var errors: [String] = []
    private let storageKey = "fisi-native-progress-v1"
    init() {
        for i in 1...5 {
            do {
                guard let url = Bundle.module.url(forResource: "course0\(i)", withExtension: "json") else {
                    errors.append("Arbeitsblatt 0\(i) fehlt.")
                    continue
                }
                let course = try JSONDecoder().decode(Course.self, from: Data(contentsOf: url))
                courses.append(course)
            } catch { errors.append("Arbeitsblatt 0\(i) konnte nicht geladen werden: \(error.localizedDescription)") }
        }
        if let data = UserDefaults.standard.data(forKey: storageKey) {
            do { responses = try JSONDecoder().decode([String: Response].self, from: data) }
            catch { errors.append("Gespeicherter Fortschritt konnte nicht gelesen werden.") }
        }
    }
    func response(_ key: String) -> Response { responses[key] ?? Response() }
    func set(_ key: String, _ response: Response) {
        responses[key] = response
        persist()
    }
    func retry(_ key: String) { responses.removeValue(forKey: key); persist() }
    private func persist() {
        if let data = try? JSONEncoder().encode(responses) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
    func key(_ course: Int, _ question: Int) -> String { "q-\(course)-\(question)" }
    func mathKey(_ course: Int, _ lesson: Int, _ question: Int) -> String { "m-\(course)-\(lesson)-\(question)" }
    func result(_ course: Int, _ qs: [Question]) -> (points: Int, max: Int, done: Int) {
        (qs.reduce(0) { $0 + (response(key(course, $1.id)).points ?? 0) },
         qs.reduce(0) { $0 + $1.points },
         qs.filter { response(key(course, $0.id)).points != nil }.count)
    }
    func grade(_ course: Int, _ points: Int, _ max: Int) -> Int {
        let p = max > 0 ? Double(points) / Double(max) * 100 : 0
        let limits = course == 5 ? [92.0,81,67,50,30] : [90.0,80,65,50,30]
        return (limits.firstIndex(where: { p >= $0 }) ?? 5) + 1
    }
    func complete05() {
        guard let course = courses.first(where: { $0.id == 5 }) else { return }
        for lesson in course.sections {
            for q in lesson.questions { responses[key(5,q.id)] = Response(values: q.answers, checked: true, points: q.points, manual: true) }
            for q in lesson.math { responses[mathKey(5,lesson.id,q.id)] = Response(values: [String(q.answer)], checked: true, points: nil, manual: true) }
        }
        persist()
    }
}
@main struct FISILearningApp: App {
    @StateObject private var store = LearningStore()
    var body: some Scene {
        WindowGroup { HomeView().environmentObject(store) }
    }
}
struct HomeView: View {
    @EnvironmentObject var store: LearningStore
    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Level 01", systemImage: "laptopcomputer")
                            .font(.title2.bold()).foregroundStyle(Color.accentColor)
                        Text("Einsteigerkurs").font(.title.bold())
                        Text("Lernen in deinem Tempo. Alle Inhalte sind lokal verfügbar.").foregroundStyle(.secondary)
                    }.padding(.vertical, 8)
                }
                Section("Arbeitsblätter 01–05") {
                    ForEach(store.courses) { c in
                        NavigationLink {
                            CourseView(course: c)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(String(format: "%02d", c.id) + " · " + c.title).font(.headline)
                                ProgressSummary(course: c.id, questions: c.questions)
                            }.padding(.vertical, 6)
                        }
                    }
                }
                if !store.errors.isEmpty {
                    Section("Hinweise") { ForEach(store.errors, id: \.self) { Text($0) } }
                }
                Section { Text("Deine Antworten werden auf diesem Gerät gespeichert. Kein Konto, keine KI und keine Internetverbindung zum Lernen erforderlich.").font(.footnote).foregroundStyle(.secondary) }
            }.navigationTitle("FISI Lernen")
        }
    }
}
struct ProgressSummary: View {
    @EnvironmentObject var store: LearningStore
    let course: Int
    let questions: [Question]
    var body: some View {
        let r = store.result(course, questions)
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: Double(r.done), total: Double(max(questions.count,1)))
            Text("\(r.points) / \(r.max) Punkte · \(r.done) / \(questions.count) bewertet").font(.subheadline).foregroundStyle(.secondary)
            if r.done == questions.count && !questions.isEmpty {
                Label("Note \(store.grade(course,r.points,r.max))", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.subheadline)
            }
        }
    }
}
struct CourseView: View {
    @EnvironmentObject var store: LearningStore
    let course: Course
    @State private var confirmComplete = false
    var body: some View {
        List {
            Section("Lernfortschritt") { ProgressSummary(course: course.id, questions: course.questions) }
            Section("Lernabschnitte") {
                ForEach(course.sections) { lesson in
                    NavigationLink {
                        LessonView(course: course.id, lesson: lesson)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("\(lesson.id). \(lesson.title)").font(.headline)
                            ProgressSummary(course: course.id, questions: lesson.questions)
                        }.padding(.vertical, 4)
                    }
                }
            }
            Section("Bewertung") {
                Text(course.id == 5 ? "Note 1 ab 92 %, 2 ab 81 %, 3 ab 67 %, 4 ab 50 %, 5 ab 30 %." : "Note 1 ab 90 %, 2 ab 80 %, 3 ab 65 %, 4 ab 50 %, 5 ab 30 %.")
                Text("Offene Antworten werden anhand der Musterlösung selbst bewertet. Kopfrechnen zählt nicht zur Note.").foregroundStyle(.secondary)
                if course.id == 5 {
                    Button("Teil 05 als vollständig richtig übernehmen") { confirmComplete = true }
                    if course.questions.contains(where: { store.response(store.key(5,$0.id)).manual }) {
                        Text("Abschluss wurde teilweise oder vollständig manuell übernommen.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }.navigationTitle("Arbeitsblatt " + String(format: "%02d", course.id))
         .alert("Abschluss übernehmen?", isPresented: $confirmComplete) {
             Button("Abbrechen", role: .cancel) {}
             Button("Übernehmen") { store.complete05() }
         } message: { Text("Teil 05 erhält alle Musterantworten und 100 Punkte. Andere Arbeitsblätter bleiben unverändert.") }
    }
}
struct LessonView: View {
    @EnvironmentObject var store: LearningStore
    let course: Int
    let lesson: Lesson
    var body: some View {
        List {
            Section("Lernfortschritt") { ProgressSummary(course: course, questions: lesson.questions) }
            Section("Lerntext") { Text(lesson.text).textSelection(.enabled).padding(.vertical, 8) }
            Section("Aufgaben") {
                ForEach(lesson.questions) { q in
                    NavigationLink {
                        QuestionView(course: course, q: q)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            let r = store.response(store.key(course,q.id))
                            Text("Aufgabe \(q.id)").font(.headline)
                            Text(q.prompt).lineLimit(2).foregroundStyle(.secondary)
                            Text(r.points.map { "\($0) / \(q.points) Punkte" } ?? "\(q.points) Punkte möglich").font(.caption)
                        }.padding(.vertical, 4)
                    }
                }
            }
            if !lesson.math.isEmpty {
                Section("Kopfrechnen · freiwillig") {
                    ForEach(lesson.math) { q in MathRow(course: course, lesson: lesson.id, q: q) }
                }
            }
        }.navigationTitle(lesson.title).navigationBarTitleDisplayMode(.inline)
    }
}
struct QuestionView: View {
    @EnvironmentObject var store: LearningStore
    let course: Int
    let q: Question
    @State private var error = ""
    @State private var selfPointsA = 0
    @State private var selfPointsB = 0
    var key: String { store.key(course,q.id) }
    var r: Response { store.response(key) }
    var multi: Bool { q.kind == "multi" }
    var selection: Bool { q.kind == "single" || multi }
    func value(_ i: Int) -> String { r.values.indices.contains(i) ? r.values[i] : "" }
    func binding(_ i: Int) -> Binding<String> {
        Binding(get: { value(i) }, set: { v in
            var next = r
            while next.values.count <= i { next.values.append("") }
            next.values[i] = v
            store.set(key,next)
            error = ""
        })
    }
    var body: some View {
        Form {
            Section("Aufgabe \(q.id) · \(q.points) Punkte") {
                Text(q.prompt).textSelection(.enabled)
            }
            Section("Deine Antwort") {
                if selection {
                    ForEach(q.options) { o in
                        Button {
                            var next = r
                            if multi {
                                if next.values.contains(o.id) { next.values.removeAll { $0 == o.id } }
                                else { next.values.append(o.id) }
                            } else { next.values = [o.id] }
                            store.set(key,next); error = ""
                        } label: {
                            HStack {
                                Image(systemName: r.values.contains(o.id) ? (multi ? "checkmark.square.fill" : "largecircle.fill.circle") : (multi ? "square" : "circle"))
                                Text(o.label).foregroundStyle(.primary)
                                Spacer()
                            }
                        }.buttonStyle(.plain).disabled(r.checked)
                    }
                } else if q.kind == "open" {
                    ForEach(0..<2, id: \.self) { i in
                        Text(i == 0 ? "Antwort a)" : "Antwort b)").font(.subheadline)
                        TextEditor(text: binding(i)).frame(minHeight: 100).disabled(r.checked)
                    }
                } else {
                    ForEach(q.items.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 8) {
                            Text("\(i+1). \(q.items[i])")
                            Picker("Antwort", selection: binding(i)) {
                                Text("Bitte auswählen").tag("")
                                ForEach(q.options) { o in Text(o.label).tag(o.id) }
                            }.pickerStyle(.menu).disabled(r.checked)
                        }
                    }
                }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if !r.checked { Button(q.kind == "open" ? "Musterlösung anzeigen" : "Antwort prüfen") { check() } }
            }
            if r.checked {
                Section("Musterlösung") {
                    if let points = r.points { Text("\(points) / \(q.points) Punkte").font(.headline).foregroundStyle(points == q.points ? Color.green : Color.primary) }
                    Text(q.solution).textSelection(.enabled)
                    if q.kind == "open" {
                        Stepper("a) \(selfPointsA) / \(q.points/2) Punkte", value: $selfPointsA, in: 0...q.points/2)
                        Stepper("b) \(selfPointsB) / \(q.points/2) Punkte", value: $selfPointsB, in: 0...q.points/2)
                        Button("Eigene Bewertung speichern") {
                            var next = r; next.points = selfPointsA + selfPointsB; next.manual = true; store.set(key,next)
                        }
                    }
                    Button("Erneut bearbeiten") { store.retry(key); selfPointsA = 0; selfPointsB = 0; error = "" }
                }
            }
        }.navigationTitle("Aufgabe \(q.id)").navigationBarTitleDisplayMode(.inline)
    }
    func check() {
        let a = r.values
        let n = selection ? (multi ? 2 : 1) : q.items.count
        guard a.count == n && a.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            error = multi ? "Bitte genau zwei Antworten auswählen." : "Bitte alle Antworten ausfüllen."; return
        }
        if q.kind == "gap" && Set(a).count != a.count { error = "Jeder Begriff darf höchstens einmal verwendet werden."; return }
        var next = r
        next.checked = true
        if q.kind == "open" { next.points = nil }
        else if multi { next.points = a.filter { q.answers.contains($0) }.count * 2 }
        else if selection { next.points = a == q.answers ? q.points : 0 }
        else { next.points = zip(a,q.answers).filter { $0.0 == $0.1 }.count }
        store.set(key,next); error = ""
    }
}
struct MathRow: View {
    @EnvironmentObject var store: LearningStore
    let course: Int
    let lesson: Int
    let q: MathQuestion
    var key: String { store.mathKey(course,lesson,q.id) }
    var response: Response { store.response(key) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(q.prompt + " =")
            TextField("Ergebnis", text: Binding(get: { response.values.first ?? "" }, set: { store.set(key,Response(values: [$0])) }))
                .keyboardType(.numberPad).textFieldStyle(.roundedBorder)
            Button("Prüfen") {
                var next = response; next.checked = true; store.set(key,next)
            }
            if response.checked {
                let correct = Int(response.values.first ?? "") == q.answer
                Text(correct ? "Richtig!" : "Lösung: \(q.answer)").foregroundStyle(correct ? Color.green : Color.red)
            }
        }.padding(.vertical, 4)
    }
}
