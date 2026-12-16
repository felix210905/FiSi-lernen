import SwiftUI
import Foundation
import Combine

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
        for (index, json) in EmbeddedCourseData.json.enumerated() {
            do {
                let course = try JSONDecoder().decode(Course.self, from: Data(json.utf8))
                courses.append(course)
            } catch {
                errors.append("Arbeitsblatt \(index + 1) konnte nicht geladen werden: \(error.localizedDescription)")
            }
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
struct ContentView: View {
    @StateObject private var store = LearningStore()
    var body: some View {
        HomeView().environmentObject(store)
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
                        Stepper("a) \(selfPointsA) / \(q.points/2) Punkte", value: $selfPointsA, in: 0...(q.points/2))
                        Stepper("b) \(selfPointsB) / \(q.points/2) Punkte", value: $selfPointsB, in: 0...(q.points/2))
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
        else { next.points = zip(a,q.answers).filter { pair in pair.0 == pair.1 }.count }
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

private enum EmbeddedCourseData {
    static let json = [
########"""
{
 "id": 1,
 "title": "IT- und Computergrundlagen",
 "sections": [
  {
   "id": 1,
   "title": "Was IT ist und was ein Computer macht",
   "text": "Lernabschnitt 1: Was IT ist und was ein Computer\nmacht\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nIT steht für Informationstechnik. Damit sind technische Möglichkeiten gemeint,\nInformationen mit Geräten und Programmen zu verarbeiten. Ein Computer ist ein\nGerät, das Daten entgegennimmt, nach Regeln verarbeitet und Ergebnisse ausgeben\nkann. Damit ein Computer sinnvoll arbeitet, erhält er passende Anweisungen. Man\nmuss dafür nicht wissen, wie jedes Bauteil im Inneren funktioniert.\n\nGrundbegriffe\nIT: die Kurzform für Informationstechnik.\n\nInformation: eine Mitteilung oder ein Inhalt, den man verstehen oder nutzen kann.\n\nDaten: Informationen in einer Form, die ein Computer bearbeiten kann.\n\nComputer: ein Gerät, das Daten annimmt, verarbeitet und Ergebnisse ausgibt.\n\nEingabe: Daten oder Befehle, die an den Computer gegeben werden.\n\nAusgabe: ein Ergebnis, das der Computer bereitstellt.\n\nSo hängen die Begriffe zusammen\nBeim Schreiben eines kurzen Textes gibst du Buchstaben ein. Der Computer\nverarbeitet die Eingabe und zeigt den Text an. Auch eine Rechnung funktioniert so:\nZahlen werden eingegeben, der Computer verarbeitet sie nach einer Regel und zeigt\ndas Ergebnis. Die gleichen Grundschritte können bei sehr verschiedenen Aufgaben\nvorkommen. Es ist hilfreich, Eingabe, Verarbeitung und Ausgabe getrennt zu\nbetrachten. So kannst du in einfachen Worten erklären, was ein Computer tut.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 1,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „IT“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Mitteilung oder ein Inhalt, den man verstehen oder nutzen kann"
      },
      {
       "id": "B",
       "label": "B) die Kurzform für Informationstechnik"
      },
      {
       "id": "C",
       "label": "C) ein Gerät, das Daten annimmt, verarbeitet und Ergebnisse ausgibt"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) die Kurzform für Informationstechnik\n\nBegründung: Das ist die im Text erklärte Bedeutung von IT."
    },
    {
     "id": 2,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein Computer kann ohne jede Eingabe oder Anweisung immer wissen, was du möchtest."
      },
      {
       "id": "B",
       "label": "B) Ein Computer kann Daten verarbeiten."
      },
      {
       "id": "C",
       "label": "C) Ausgabe bedeutet ausschließlich, einen Befehl einzugeben."
      },
      {
       "id": "D",
       "label": "D) IT ist die Abkürzung für Informationstechnik."
      }
     ],
     "items": [],
     "answers": [
      "B",
      "D"
     ],
     "solution": "Richtig sind: B) Ein Computer kann Daten verarbeiten. / D) IT ist die Abkürzung für\nInformationstechnik.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 3,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "IT bedeutet: die Kurzform für Informationstechnik.",
      "Information bedeutet: ein Gerät, das Daten annimmt, verarbeitet und Ergebnisse ausgibt.",
      "Eingabe bedeutet: Daten oder Befehle, die an den Computer gegeben werden.",
      "Computer bedeutet: Informationen in einer Form, die ein Computer bearbeiten kann."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: IT bedeutet: die Kurzform für Informationstechnik.\n\n2. Falsch: Information bedeutet: ein Gerät, das Daten annimmt, verarbeitet und Ergebnisse\nausgibt.\n\n3. Richtig: Eingabe bedeutet: Daten oder Befehle, die an den Computer gegeben werden.\n\n4. Falsch: Computer bedeutet: Informationen in einer Form, die ein Computer bearbeiten\nkann.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 4,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "IT",
       "label": "IT"
      },
      {
       "id": "Information",
       "label": "Information"
      },
      {
       "id": "Daten",
       "label": "Daten"
      },
      {
       "id": "Computer",
       "label": "Computer"
      },
      {
       "id": "Eingabe",
       "label": "Eingabe"
      },
      {
       "id": "Ausgabe",
       "label": "Ausgabe"
      }
     ],
     "items": [
      "… - Begriff für: Informationen in einer Form, die ein Computer bearbeiten kann",
      "… - Begriff für: Daten oder Befehle, die an den Computer gegeben werden",
      "… - Begriff für: eine Mitteilung oder ein Inhalt, den man verstehen oder nutzen kann",
      "… - Begriff für: ein Ergebnis, das der Computer bereitstellt"
     ],
     "answers": [
      "Daten",
      "Eingabe",
      "Information",
      "Ausgabe"
     ],
     "solution": "Einzutragen sind: 1. Daten; 2. Eingabe; 3. Information; 4. Ausgabe.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 5,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Gerät, das Daten annimmt, verarbeitet und Ergebnisse ausgibt"
      },
      {
       "id": "B",
       "label": "B) die Kurzform für Informationstechnik"
      },
      {
       "id": "C",
       "label": "C) ein Ergebnis, das der Computer bereitstellt"
      },
      {
       "id": "D",
       "label": "D) eine Mitteilung oder ein Inhalt, den man verstehen oder nutzen kann"
      }
     ],
     "items": [
      "IT: …",
      "Information: …",
      "Computer: …",
      "Ausgabe: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: IT - die Kurzform für Informationstechnik; Information - eine Mitteilung oder ein\nInhalt, den man verstehen oder nutzen kann; Computer - ein Gerät, das Daten annimmt, verarbeitet\nund Ergebnisse ausgibt; Ausgabe - ein Ergebnis, das der Computer bereitstellt.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 6,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Erkläre mit eigenen Worten, was IT bedeutet. (3 Punkte)\n\nb) Beschreibe die drei Grundschritte bei der Arbeit eines Computers. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Erkläre mit eigenen Worten, was IT bedeutet.\n\nMusterantwort: IT bedeutet Informationstechnik. Dazu gehört, dass Geräte und Programme\nInformationen bearbeiten.\n\nb) Beschreibe die drei Grundschritte bei der Arbeit eines Computers.\n\nMusterantwort: Zuerst erfolgt eine Eingabe, dann verarbeitet der Computer die Daten,\nanschließend erfolgt eine Ausgabe.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 7,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du tippst die Zahlen 4 und 5 ein. Auf dem Bildschirm erscheint nach einer\nRechnung die Zahl 9.\n\na) Was ist in diesem Beispiel die Eingabe? (4 Punkte)\n\nb) Was ist die Ausgabe, und was passiert dazwischen? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du tippst die Zahlen 4 und 5 ein. Auf dem Bildschirm erscheint nach einer\nRechnung die Zahl 9.\n\na) Was ist in diesem Beispiel die Eingabe?\n\nMusterantwort: Die Zahlen 4 und 5 sowie der Rechenbefehl werden eingegeben.\n\nb) Was ist die Ausgabe, und was passiert dazwischen?\n\nMusterantwort: Die Ausgabe ist 9. Dazwischen verarbeitet der Computer die eingegebenen\nDaten nach der Rechenregel.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 2,
   "title": "Hardware und Software unterscheiden",
   "text": "Lernabschnitt 2: Hardware und Software\nunterscheiden\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Computer besteht nicht nur aus sichtbaren Teilen. Für die Arbeit sind sowohl\nGeräte als auch Programme wichtig. Hardware heißt die Gesamtheit der körperlichen\nTeile, die du anfassen kannst. Software sind Programme und Anweisungen, die auf\nder Hardware ausgeführt werden. Die Begriffe beschreiben also zwei verschiedene\nSeiten eines Computers.\n\nGrundbegriffe\nHardware: alle anfassbaren Teile eines Computers.\n\nSoftware: Programme und Anweisungen für den Computer.\n\nBildschirm: Hardware, auf der Ergebnisse sichtbar werden.\n\nTastatur: Hardware zum Eingeben von Zeichen.\n\nProgramm: Software mit Anweisungen für eine bestimmte Aufgabe.\n\nZusammenspiel: Hardware und Software arbeiten gemeinsam an einer Aufgabe.\n\nSo hängen die Begriffe zusammen\nWenn du mit einem Programm einen Brief schreibst, ist das Schreibprogramm\nSoftware. Die Tastatur, mit der du tippst, ist Hardware. Der Bildschirm, auf dem du\nden Brief siehst, ist ebenfalls Hardware. Hardware ohne geeignete Software kann\nviele gewünschte Aufgaben nicht erledigen. Ein Programm wiederum braucht ein\nGerät, auf dem es ausgeführt wird. Deshalb ist die Unterscheidung wichtig, aber die\nZusammenarbeit genauso wichtig. Frage dich bei einem Beispiel immer zuerst: Ist es\nein Gegenstand oder eine Folge von Anweisungen?\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 8,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Software“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Software mit Anweisungen für eine bestimmte Aufgabe"
      },
      {
       "id": "B",
       "label": "B) Hardware, auf der Ergebnisse sichtbar werden"
      },
      {
       "id": "C",
       "label": "C) Programme und Anweisungen für den Computer"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) Programme und Anweisungen für den Computer\n\nBegründung: Das ist die im Text erklärte Bedeutung von Software."
    },
    {
     "id": 9,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Eine Tastatur gehört zur Hardware."
      },
      {
       "id": "B",
       "label": "B) Ein Schreibprogramm ist Software."
      },
      {
       "id": "C",
       "label": "C) Software muss immer ein anfassbarer Gegenstand sein."
      },
      {
       "id": "D",
       "label": "D) Ein Bildschirm ist ein Programm."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "B"
     ],
     "solution": "Richtig sind: A) Eine Tastatur gehört zur Hardware. / B) Ein Schreibprogramm ist Software.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 10,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Hardware bedeutet: alle anfassbaren Teile eines Computers.",
      "Software bedeutet: Hardware zum Eingeben von Zeichen.",
      "Programm bedeutet: Software mit Anweisungen für eine bestimmte Aufgabe.",
      "Tastatur bedeutet: Hardware, auf der Ergebnisse sichtbar werden."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Hardware bedeutet: alle anfassbaren Teile eines Computers.\n\n2. Falsch: Software bedeutet: Hardware zum Eingeben von Zeichen.\n\n3. Richtig: Programm bedeutet: Software mit Anweisungen für eine bestimmte Aufgabe.\n\n4. Falsch: Tastatur bedeutet: Hardware, auf der Ergebnisse sichtbar werden.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 11,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Hardware",
       "label": "Hardware"
      },
      {
       "id": "Software",
       "label": "Software"
      },
      {
       "id": "Bildschirm",
       "label": "Bildschirm"
      },
      {
       "id": "Tastatur",
       "label": "Tastatur"
      },
      {
       "id": "Programm",
       "label": "Programm"
      },
      {
       "id": "Zusammenspiel",
       "label": "Zusammenspiel"
      }
     ],
     "items": [
      "… - Begriff für: Hardware, auf der Ergebnisse sichtbar werden",
      "… - Begriff für: Software mit Anweisungen für eine bestimmte Aufgabe",
      "… - Begriff für: Programme und Anweisungen für den Computer",
      "… - Begriff für: Hardware und Software arbeiten gemeinsam an einer Aufgabe"
     ],
     "answers": [
      "Bildschirm",
      "Programm",
      "Software",
      "Zusammenspiel"
     ],
     "solution": "Einzutragen sind: 1. Bildschirm; 2. Programm; 3. Software; 4. Zusammenspiel.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 12,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) Hardware zum Eingeben von Zeichen"
      },
      {
       "id": "B",
       "label": "B) alle anfassbaren Teile eines Computers"
      },
      {
       "id": "C",
       "label": "C) Hardware und Software arbeiten gemeinsam an einer Aufgabe"
      },
      {
       "id": "D",
       "label": "D) Programme und Anweisungen für den Computer"
      }
     ],
     "items": [
      "Hardware: …",
      "Software: …",
      "Tastatur: …",
      "Zusammenspiel: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Hardware - alle anfassbaren Teile eines Computers; Software - Programme und\nAnweisungen für den Computer; Tastatur - Hardware zum Eingeben von Zeichen; Zusammenspiel -\nHardware und Software arbeiten gemeinsam an einer Aufgabe.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 13,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Woran erkennst du den Unterschied zwischen Hardware und Software? (3 Punkte)\n\nb) Erkläre, warum beide für die Arbeit am Computer zusammengehören. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Woran erkennst du den Unterschied zwischen Hardware und Software?\n\nMusterantwort: Hardware ist anfassbar; Software besteht aus Programmen\nbeziehungsweise Anweisungen.\n\nb) Erkläre, warum beide für die Arbeit am Computer zusammengehören.\n\nMusterantwort: Das Programm gibt vor, was getan werden soll. Die Hardware führt die\nArbeit aus und zeigt beispielsweise ein Ergebnis.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 14,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du schreibst am Computer eine kurze Nachricht mit einer Tastatur und\neinem Schreibprogramm.\n\na) Nenne zwei Hardwareteile aus der Situation. (4 Punkte)\n\nb) Was ist die Software in dieser Situation? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du schreibst am Computer eine kurze Nachricht mit einer Tastatur und einem\nSchreibprogramm.\n\na) Nenne zwei Hardwareteile aus der Situation.\n\nMusterantwort: Tastatur und Computer; auch der Bildschirm ist ein passendes\nHardwarebeispiel.\n\nb) Was ist die Software in dieser Situation?\n\nMusterantwort: Das Schreibprogramm ist die Software, in dem die Nachricht entsteht.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 3,
   "title": "Eingabe- und Ausgabegeräte",
   "text": "Lernabschnitt 3: Eingabe- und Ausgabegeräte\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Computer kann mit verschiedenen Geräten verbunden sein. Manche Geräte helfen\ndir, Informationen oder Befehle einzugeben. Andere zeigen oder liefern dir\nErgebnisse. Ein Eingabegerät sendet Informationen zum Computer. Ein Ausgabegerät\ngibt Ergebnisse des Computers wieder. Um die Richtung zu erkennen, frage: Geht die\nInformation zum Computer oder vom Computer zum Menschen?\n\nGrundbegriffe\nEingabegerät: ein Gerät, mit dem Daten zum Computer gelangen.\n\nAusgabegerät: ein Gerät, das Ergebnisse des Computers wiedergibt.\n\nMaus: ein Eingabegerät zur Auswahl und Steuerung.\n\nTastatur: ein Eingabegerät für Zeichen und Befehle.\n\nMonitor: ein Ausgabegerät, das Bilder und Texte zeigt.\n\nDrucker: ein Ausgabegerät, das Ergebnisse auf Papier ausgibt.\n\nSo hängen die Begriffe zusammen\nMit der Maus wählst du zum Beispiel eine Schaltfläche aus. Mit der Tastatur schreibst\ndu einen Satz. Beides sind Eingaben. Sobald der Satz auf dem Monitor erscheint,\nsiehst du eine Ausgabe. Wenn du ihn auf Papier benötigst, kann ein Drucker die\nAusgabe übernehmen. Ein Gerät lässt sich deshalb nach seiner Aufgabe einordnen. Es\nhilft, mehrere Geräte in einer konkreten Handlung zu betrachten: erst die Eingabe,\ndann die Ausgabe. Die Unterscheidung beschreibt nicht den Preis oder die Größe\neines Geräts, sondern die Richtung seiner Informationen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 15,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Maus“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Eingabegerät zur Auswahl und Steuerung"
      },
      {
       "id": "B",
       "label": "B) ein Ausgabegerät, das Ergebnisse auf Papier ausgibt"
      },
      {
       "id": "C",
       "label": "C) ein Eingabegerät für Zeichen und Befehle"
      }
     ],
     "items": [],
     "answers": [
      "A"
     ],
     "solution": "Richtig: A) ein Eingabegerät zur Auswahl und Steuerung\n\nBegründung: Das ist die im Text erklärte Bedeutung von Maus."
    },
    {
     "id": 16,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Eine Tastatur zeigt ausschließlich Ergebnisse an."
      },
      {
       "id": "B",
       "label": "B) Ein Drucker ist normalerweise ein Eingabegerät."
      },
      {
       "id": "C",
       "label": "C) Mit einer Maus kannst du Eingaben machen."
      },
      {
       "id": "D",
       "label": "D) Ein Monitor dient normalerweise der Ausgabe."
      }
     ],
     "items": [],
     "answers": [
      "C",
      "D"
     ],
     "solution": "Richtig sind: C) Mit einer Maus kannst du Eingaben machen. / D) Ein Monitor dient\nnormalerweise der Ausgabe.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 17,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Eingabegerät bedeutet: ein Gerät, mit dem Daten zum Computer gelangen.",
      "Ausgabegerät bedeutet: ein Eingabegerät für Zeichen und Befehle.",
      "Monitor bedeutet: ein Ausgabegerät, das Bilder und Texte zeigt.",
      "Tastatur bedeutet: ein Eingabegerät zur Auswahl und Steuerung."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Eingabegerät bedeutet: ein Gerät, mit dem Daten zum Computer gelangen.\n\n2. Falsch: Ausgabegerät bedeutet: ein Eingabegerät für Zeichen und Befehle.\n\n3. Richtig: Monitor bedeutet: ein Ausgabegerät, das Bilder und Texte zeigt.\n\n4. Falsch: Tastatur bedeutet: ein Eingabegerät zur Auswahl und Steuerung.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 18,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Eingabegerät",
       "label": "Eingabegerät"
      },
      {
       "id": "Ausgabegerät",
       "label": "Ausgabegerät"
      },
      {
       "id": "Maus",
       "label": "Maus"
      },
      {
       "id": "Tastatur",
       "label": "Tastatur"
      },
      {
       "id": "Monitor",
       "label": "Monitor"
      },
      {
       "id": "Drucker",
       "label": "Drucker"
      }
     ],
     "items": [
      "… - Begriff für: ein Eingabegerät zur Auswahl und Steuerung",
      "… - Begriff für: ein Ausgabegerät, das Bilder und Texte zeigt",
      "… - Begriff für: ein Gerät, das Ergebnisse des Computers wiedergibt",
      "… - Begriff für: ein Ausgabegerät, das Ergebnisse auf Papier ausgibt"
     ],
     "answers": [
      "Maus",
      "Monitor",
      "Ausgabegerät",
      "Drucker"
     ],
     "solution": "Einzutragen sind: 1. Maus; 2. Monitor; 3. Ausgabegerät; 4. Drucker.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 19,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Eingabegerät für Zeichen und Befehle"
      },
      {
       "id": "B",
       "label": "B) ein Gerät, mit dem Daten zum Computer gelangen"
      },
      {
       "id": "C",
       "label": "C) ein Ausgabegerät, das Ergebnisse auf Papier ausgibt"
      },
      {
       "id": "D",
       "label": "D) ein Gerät, das Ergebnisse des Computers wiedergibt"
      }
     ],
     "items": [
      "Eingabegerät: …",
      "Ausgabegerät: …",
      "Tastatur: …",
      "Drucker: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Eingabegerät - ein Gerät, mit dem Daten zum Computer gelangen; Ausgabegerät -\nein Gerät, das Ergebnisse des Computers wiedergibt; Tastatur - ein Eingabegerät für Zeichen und\nBefehle; Drucker - ein Ausgabegerät, das Ergebnisse auf Papier ausgibt.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 20,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Erkläre den Unterschied zwischen Eingabe- und Ausgabegeräten. (3 Punkte)\n\nb) Nenne zwei Eingabegeräte und zwei Ausgabegeräte. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Erkläre den Unterschied zwischen Eingabe- und Ausgabegeräten.\n\nMusterantwort: Eingabegeräte liefern Daten oder Befehle an den Computer. Ausgabegeräte\nzeigen oder liefern Ergebnisse.\n\nb) Nenne zwei Eingabegeräte und zwei Ausgabegeräte.\n\nMusterantwort: Eingabe: Maus, Tastatur. Ausgabe: Monitor, Drucker.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 21,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du schreibst einen Satz und druckst ihn anschließend aus.\n\na) Welche Eingabe findet statt und mit welchem Gerät? (4 Punkte)\n\nb) Welche beiden Ausgaben sind möglich? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du schreibst einen Satz und druckst ihn anschließend aus.\n\na) Welche Eingabe findet statt und mit welchem Gerät?\n\nMusterantwort: Der Satz wird mit der Tastatur eingegeben.\n\nb) Welche beiden Ausgaben sind möglich?\n\nMusterantwort: Der Satz kann auf dem Monitor angezeigt und mit dem Drucker auf Papier\nausgegeben werden.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 4,
   "title": "Computer im Alltag",
   "text": "Lernabschnitt 4: Computer im Alltag\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nComputer unterstützen viele alltägliche Aufgaben. Du verwendest sie zum Schreiben,\nNachschlagen, Lernen oder zum Verwalten von Informationen. Ein Computer muss\ndabei nicht immer wie ein klassischer Schreibtisch-PC aussehen. Entscheidend ist,\ndass das Gerät Daten verarbeitet. Oft arbeiten Menschen mit den Ergebnissen und\nentscheiden anschließend selbst, was sie tun.\n\nGrundbegriffe\nAlltagsaufgabe: eine Tätigkeit, die im täglichen Leben vorkommt.\n\nTextverarbeitung: das Schreiben und Bearbeiten von Texten mit einem Programm.\n\nSuche: das gezielte Finden benötigter Informationen.\n\nLernen: das Üben und Verstehen neuer Inhalte.\n\nVerwaltung: das geordnete Bearbeiten von Informationen.\n\nErgebnis: das, was nach der Verarbeitung bereitsteht.\n\nSo hängen die Begriffe zusammen\nBeim Schreiben einer Einkaufsliste nutzt du Textverarbeitung. Beim Suchen nach\neiner Information gibst du eine Suchanfrage ein und liest das Ergebnis. Beim Lernen\nkönnen Fragen und eigene Antworten helfen, etwas zu wiederholen. Auch das Ordnen\nvon Notizen oder Dateien ist eine Form der Verwaltung. Bei allen Beispielen kannst du\ndie Aufgabe benennen, die Eingabe erkennen und das gewünschte Ergebnis\nbeschreiben. Der Computer hilft bei der Verarbeitung. Er nimmt dir jedoch nicht\nautomatisch jede Entscheidung ab: Du musst selbst prüfen, ob ein Ergebnis zu\ndeinem Ziel passt.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 22,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Lernen“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) das geordnete Bearbeiten von Informationen"
      },
      {
       "id": "B",
       "label": "B) eine Tätigkeit, die im täglichen Leben vorkommt"
      },
      {
       "id": "C",
       "label": "C) das Üben und Verstehen neuer Inhalte"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) das Üben und Verstehen neuer Inhalte\n\nBegründung: Das ist die im Text erklärte Bedeutung von Lernen."
    },
    {
     "id": 23,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Mit Programmen lassen sich Texte bearbeiten."
      },
      {
       "id": "B",
       "label": "B) Wer einen Computer verwendet, muss nie selbst Ergebnisse prüfen."
      },
      {
       "id": "C",
       "label": "C) Computer können beim Lernen eingesetzt werden."
      },
      {
       "id": "D",
       "label": "D) Ein Computer ist ausschließlich zum Spielen geeignet."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Mit Programmen lassen sich Texte bearbeiten. / C) Computer können beim\nLernen eingesetzt werden.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 24,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Alltagsaufgabe bedeutet: eine Tätigkeit, die im täglichen Leben vorkommt.",
      "Textverarbeitung bedeutet: das Üben und Verstehen neuer Inhalte.",
      "Verwaltung bedeutet: das geordnete Bearbeiten von Informationen.",
      "Lernen bedeutet: das gezielte Finden benötigter Informationen."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Alltagsaufgabe bedeutet: eine Tätigkeit, die im täglichen Leben vorkommt.\n\n2. Falsch: Textverarbeitung bedeutet: das Üben und Verstehen neuer Inhalte.\n\n3. Richtig: Verwaltung bedeutet: das geordnete Bearbeiten von Informationen.\n\n4. Falsch: Lernen bedeutet: das gezielte Finden benötigter Informationen.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 25,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Alltagsaufgabe",
       "label": "Alltagsaufgabe"
      },
      {
       "id": "Textverarbeitung",
       "label": "Textverarbeitung"
      },
      {
       "id": "Suche",
       "label": "Suche"
      },
      {
       "id": "Lernen",
       "label": "Lernen"
      },
      {
       "id": "Verwaltung",
       "label": "Verwaltung"
      },
      {
       "id": "Ergebnis",
       "label": "Ergebnis"
      }
     ],
     "items": [
      "… - Begriff für: das gezielte Finden benötigter Informationen",
      "… - Begriff für: das geordnete Bearbeiten von Informationen",
      "… - Begriff für: das Schreiben und Bearbeiten von Texten mit einem Programm",
      "… - Begriff für: das, was nach der Verarbeitung bereitsteht"
     ],
     "answers": [
      "Suche",
      "Verwaltung",
      "Textverarbeitung",
      "Ergebnis"
     ],
     "solution": "Einzutragen sind: 1. Suche; 2. Verwaltung; 3. Textverarbeitung; 4. Ergebnis.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 26,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) das Üben und Verstehen neuer Inhalte"
      },
      {
       "id": "B",
       "label": "B) eine Tätigkeit, die im täglichen Leben vorkommt"
      },
      {
       "id": "C",
       "label": "C) das, was nach der Verarbeitung bereitsteht"
      },
      {
       "id": "D",
       "label": "D) das Schreiben und Bearbeiten von Texten mit einem Programm"
      }
     ],
     "items": [
      "Alltagsaufgabe: …",
      "Textverarbeitung: …",
      "Lernen: …",
      "Ergebnis: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Alltagsaufgabe - eine Tätigkeit, die im täglichen Leben vorkommt;\nTextverarbeitung - das Schreiben und Bearbeiten von Texten mit einem Programm; Lernen - das\nÜben und Verstehen neuer Inhalte; Ergebnis - das, was nach der Verarbeitung bereitsteht.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 27,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Beschreibe zwei sinnvolle Einsatzmöglichkeiten von Computern im Alltag. (3 Punkte)\n\nb) Warum solltest du Ergebnisse eines Computers trotzdem ansehen? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Beschreibe zwei sinnvolle Einsatzmöglichkeiten von Computern im Alltag.\n\nMusterantwort: Zum Beispiel einen Brief schreiben und Lerninhalte üben; auch\nInformationen suchen oder Notizen verwalten passen.\n\nb) Warum solltest du Ergebnisse eines Computers trotzdem ansehen?\n\nMusterantwort: Der Computer liefert Ergebnisse, aber du musst entscheiden, ob sie zu\ndeiner Aufgabe passen.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 28,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du möchtest deine Lernnotizen sammeln, einen kurzen Text schreiben\nund ihn später lesen.\n\na) Bei welchen Tätigkeiten hilft dir der Computer? (4 Punkte)\n\nb) Was solltest du vor der Nutzung des Ergebnisses selbst überprüfen? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du möchtest deine Lernnotizen sammeln, einen kurzen Text schreiben und ihn\nspäter lesen.\n\na) Bei welchen Tätigkeiten hilft dir der Computer?\n\nMusterantwort: Er hilft, Notizen zu verwalten und den Text zu schreiben beziehungsweise zu\nbearbeiten.\n\nb) Was solltest du vor der Nutzung des Ergebnisses selbst überprüfen?\n\nMusterantwort: Ob die Notizen vollständig und der geschriebene Text für dein Ziel passend\nsind.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 5,
   "title": "Beruf Fachinformatiker für Systemintegration",
   "text": "Lernabschnitt 5: Beruf Fachinformatiker für\nSystemintegration\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nFachinformatikerinnen und Fachinformatiker für Systemintegration kümmern sich\ndarum, dass IT-Systeme in einer Arbeitsumgebung zuverlässig nutzbar sind. Dabei\nbeschäftigen sie sich mit Computern, ihren Programmen und der Verbindung\nzwischen Geräten. Sie richten Dinge ein, helfen bei Problemen und erklären Menschen\nverständlich, wie eine Lösung funktioniert. Sie arbeiten also sowohl mit Technik als\nauch mit Menschen.\n\nGrundbegriffe\nSystemintegration: das sinnvolle Zusammenbringen von IT-Geräten und\nProgrammen.\n\nEinrichtung: einen Computer oder ein System für die Nutzung vorbereiten.\n\nBetreuung: bei Fragen oder Problemen mit IT helfen.\n\nFehlersuche: eine Ursache für ein Problem Schritt für Schritt suchen.\n\nErklärung: einem Menschen eine technische Sache verständlich machen.\n\nZusammenarbeit: mit anderen Menschen eine Aufgabe lösen.\n\nSo hängen die Begriffe zusammen\nEin neuer Arbeitsplatz kann beispielsweise einen vorbereiteten Computer benötigen.\nBei einer einfachen Frage erklärt die Fachkraft die Bedienung. Wenn etwas nicht\nfunktioniert, ist eine geordnete Fehlersuche besser als wahlloses Ausprobieren.\nFachliche Aufgaben sind dabei nicht die einzigen Aufgaben: zuhören, Rückfragen\nstellen und Ergebnisse klar beschreiben gehören ebenfalls dazu. Anfänger müssen\ndafür noch keine komplizierten Systeme kennen. Wichtig ist zunächst, die\nGrundaufgaben des Berufs zu unterscheiden und zu verstehen, dass Technik so\neingerichtet werden soll, dass Menschen sie zuverlässig verwenden können.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 29,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Erklärung“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) einen Computer oder ein System für die Nutzung vorbereiten"
      },
      {
       "id": "B",
       "label": "B) einem Menschen eine technische Sache verständlich machen"
      },
      {
       "id": "C",
       "label": "C) mit anderen Menschen eine Aufgabe lösen"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) einem Menschen eine technische Sache verständlich machen\n\nBegründung: Das ist die im Text erklärte Bedeutung von Erklärung."
    },
    {
     "id": 30,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Bei der Systemintegration gehört Hilfe bei IT-Problemen zum Beruf."
      },
      {
       "id": "B",
       "label": "B) Ein Fachinformatiker muss nie mit anderen Menschen zusammenarbeiten."
      },
      {
       "id": "C",
       "label": "C) Verständliche Erklärungen sind bei der IT-Betreuung wichtig."
      },
      {
       "id": "D",
       "label": "D) Systemintegration bedeutet, ausschließlich Geräte zu verkaufen."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Bei der Systemintegration gehört Hilfe bei IT-Problemen zum Beruf. / C)\nVerständliche Erklärungen sind bei der IT-Betreuung wichtig.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 31,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Systemintegration bedeutet: das sinnvolle Zusammenbringen von IT-Geräten und Programmen.",
      "Einrichtung bedeutet: eine Ursache für ein Problem Schritt für Schritt suchen.",
      "Erklärung bedeutet: einem Menschen eine technische Sache verständlich machen.",
      "Fehlersuche bedeutet: bei Fragen oder Problemen mit IT helfen."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Systemintegration bedeutet: das sinnvolle Zusammenbringen von IT-Geräten und\nProgrammen.\n\n2. Falsch: Einrichtung bedeutet: eine Ursache für ein Problem Schritt für Schritt suchen.\n\n3. Richtig: Erklärung bedeutet: einem Menschen eine technische Sache verständlich\nmachen.\n\n4. Falsch: Fehlersuche bedeutet: bei Fragen oder Problemen mit IT helfen.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 32,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Systemintegration",
       "label": "Systemintegration"
      },
      {
       "id": "Einrichtung",
       "label": "Einrichtung"
      },
      {
       "id": "Betreuung",
       "label": "Betreuung"
      },
      {
       "id": "Fehlersuche",
       "label": "Fehlersuche"
      },
      {
       "id": "Erklärung",
       "label": "Erklärung"
      },
      {
       "id": "Zusammenarbeit",
       "label": "Zusammenarbeit"
      }
     ],
     "items": [
      "… - Begriff für: bei Fragen oder Problemen mit IT helfen",
      "… - Begriff für: einem Menschen eine technische Sache verständlich machen",
      "… - Begriff für: einen Computer oder ein System für die Nutzung vorbereiten",
      "… - Begriff für: mit anderen Menschen eine Aufgabe lösen"
     ],
     "answers": [
      "Betreuung",
      "Erklärung",
      "Einrichtung",
      "Zusammenarbeit"
     ],
     "solution": "Einzutragen sind: 1. Betreuung; 2. Erklärung; 3. Einrichtung; 4. Zusammenarbeit.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 33,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Ursache für ein Problem Schritt für Schritt suchen"
      },
      {
       "id": "B",
       "label": "B) das sinnvolle Zusammenbringen von IT-Geräten und Programmen"
      },
      {
       "id": "C",
       "label": "C) mit anderen Menschen eine Aufgabe lösen"
      },
      {
       "id": "D",
       "label": "D) einen Computer oder ein System für die Nutzung vorbereiten"
      }
     ],
     "items": [
      "Systemintegration: …",
      "Einrichtung: …",
      "Fehlersuche: …",
      "Zusammenarbeit: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Systemintegration - das sinnvolle Zusammenbringen von IT-Geräten und\nProgrammen; Einrichtung - einen Computer oder ein System für die Nutzung vorbereiten;\nFehlersuche - eine Ursache für ein Problem Schritt für Schritt suchen; Zusammenarbeit - mit\nanderen Menschen eine Aufgabe lösen.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 34,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Nenne drei typische Tätigkeiten im Bereich Systemintegration. (3 Punkte)\n\nb) Warum ist eine verständliche Erklärung Teil der Arbeit? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Nenne drei typische Tätigkeiten im Bereich Systemintegration.\n\nMusterantwort: Zum Beispiel IT einrichten, Fragen beantworten und bei Fehlern\nsystematisch nach einer Ursache suchen.\n\nb) Warum ist eine verständliche Erklärung Teil der Arbeit?\n\nMusterantwort: Die nutzenden Menschen sollen verstehen, was passiert und wie sie mit der\nTechnik umgehen können.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 35,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: In einem Büro startet ein Computer nicht wie erwartet. Eine Mitarbeiterin\nbittet um Hilfe.\n\na) Welche Aufgabe kann die IT-Fachkraft übernehmen? (4 Punkte)\n\nb) Wie sollte die Fachkraft mit der Mitarbeiterin sprechen? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: In einem Büro startet ein Computer nicht wie erwartet. Eine Mitarbeiterin bittet\num Hilfe.\n\na) Welche Aufgabe kann die IT-Fachkraft übernehmen?\n\nMusterantwort: Sie kann gezielt nach der Fehlerursache suchen und bei der Behebung\nunterstützen.\n\nb) Wie sollte die Fachkraft mit der Mitarbeiterin sprechen?\n\nMusterantwort: Ruhig zuhören, Fragen stellen und die nächsten Schritte einfach und\nverständlich erklären.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  }
 ]
}
"""########,
########"""
{
 "id": 2,
 "title": "Computerhardware",
 "sections": [
  {
   "id": 1,
   "title": "Aufbau und Mainboard",
   "text": "Lernabschnitt 1: Aufbau und Mainboard\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nIm Inneren eines Computers arbeiten mehrere Bauteile zusammen. Jedes hat eine\nbestimmte Aufgabe. Das Mainboard ist die große Platine, auf der wichtige Teile\nangeschlossen oder eingesetzt werden. Es verbindet die Bauteile miteinander, damit\nsie Daten austauschen können. Beim Betrachten eines Computers hilft es, die\nBauteile nicht nur am Namen, sondern vor allem an ihrer Aufgabe zu erkennen.\n\nGrundbegriffe\nBauteil: ein einzelner Bestandteil des Computers.\n\nGehäuse: die äußere Hülle, in der PC-Teile untergebracht sind.\n\nMainboard: die zentrale Platine, die wichtige Bauteile verbindet.\n\nAnschluss: eine Stelle, an der ein Gerät oder Bauteil verbunden wird.\n\nVerbindung: die Möglichkeit für Bauteile, Daten auszutauschen.\n\nAufbau: die Anordnung und Zusammenarbeit verschiedener Bestandteile.\n\nSo hängen die Begriffe zusammen\nDas Gehäuse bietet Platz für Mainboard und weitere Teile. Auf beziehungsweise an\ndem Mainboard befinden sich passende Verbindungen zu anderen Bauteilen. Wenn du\ndir einen PC wie einen gemeinsamen Arbeitsplatz vorstellst, sind die einzelnen\nBauteile für verschiedene Arbeiten zuständig. Damit die Arbeit funktioniert, müssen\nsie miteinander verbunden sein. Das Mainboard übernimmt dabei die wichtige\nAufgabe einer gemeinsamen Grundlage. Es allein führt nicht alle Arbeiten aus. Du\nsolltest deshalb zwei Fragen getrennt beantworten können: Wo befindet sich das\nBauteil, und wofür wird es gebraucht?\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 1,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Bauteil“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) die äußere Hülle, in der PC-Teile untergebracht sind"
      },
      {
       "id": "B",
       "label": "B) ein einzelner Bestandteil des Computers"
      },
      {
       "id": "C",
       "label": "C) eine Stelle, an der ein Gerät oder Bauteil verbunden wird"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) ein einzelner Bestandteil des Computers\n\nBegründung: Das ist die im Text erklärte Bedeutung von Bauteil."
    },
    {
     "id": 2,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Das Mainboard ist einfach nur ein anderes Wort für Bildschirm."
      },
      {
       "id": "B",
       "label": "B) Das Mainboard verbindet wichtige Computerteile."
      },
      {
       "id": "C",
       "label": "C) Computerbauteile haben grundsätzlich keine unterschiedlichen Aufgaben."
      },
      {
       "id": "D",
       "label": "D) Im Gehäuse sind Teile eines Computers untergebracht."
      }
     ],
     "items": [],
     "answers": [
      "B",
      "D"
     ],
     "solution": "Richtig sind: B) Das Mainboard verbindet wichtige Computerteile. / D) Im Gehäuse sind Teile\neines Computers untergebracht.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 3,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Bauteil bedeutet: ein einzelner Bestandteil des Computers.",
      "Gehäuse bedeutet: eine Stelle, an der ein Gerät oder Bauteil verbunden wird.",
      "Verbindung bedeutet: die Möglichkeit für Bauteile, Daten auszutauschen.",
      "Anschluss bedeutet: die zentrale Platine, die wichtige Bauteile verbindet."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Bauteil bedeutet: ein einzelner Bestandteil des Computers.\n\n2. Falsch: Gehäuse bedeutet: eine Stelle, an der ein Gerät oder Bauteil verbunden wird.\n\n3. Richtig: Verbindung bedeutet: die Möglichkeit für Bauteile, Daten auszutauschen.\n\n4. Falsch: Anschluss bedeutet: die zentrale Platine, die wichtige Bauteile verbindet.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 4,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Bauteil",
       "label": "Bauteil"
      },
      {
       "id": "Gehäuse",
       "label": "Gehäuse"
      },
      {
       "id": "Mainboard",
       "label": "Mainboard"
      },
      {
       "id": "Anschluss",
       "label": "Anschluss"
      },
      {
       "id": "Verbindung",
       "label": "Verbindung"
      },
      {
       "id": "Aufbau",
       "label": "Aufbau"
      }
     ],
     "items": [
      "… - Begriff für: die zentrale Platine, die wichtige Bauteile verbindet",
      "… - Begriff für: die Möglichkeit für Bauteile, Daten auszutauschen",
      "… - Begriff für: die äußere Hülle, in der PC-Teile untergebracht sind",
      "… - Begriff für: die Anordnung und Zusammenarbeit verschiedener Bestandteile"
     ],
     "answers": [
      "Mainboard",
      "Verbindung",
      "Gehäuse",
      "Aufbau"
     ],
     "solution": "Einzutragen sind: 1. Mainboard; 2. Verbindung; 3. Gehäuse; 4. Aufbau.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 5,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Stelle, an der ein Gerät oder Bauteil verbunden wird"
      },
      {
       "id": "B",
       "label": "B) ein einzelner Bestandteil des Computers"
      },
      {
       "id": "C",
       "label": "C) die Anordnung und Zusammenarbeit verschiedener Bestandteile"
      },
      {
       "id": "D",
       "label": "D) die äußere Hülle, in der PC-Teile untergebracht sind"
      }
     ],
     "items": [
      "Bauteil: …",
      "Gehäuse: …",
      "Anschluss: …",
      "Aufbau: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Bauteil - ein einzelner Bestandteil des Computers; Gehäuse - die äußere Hülle, in\nder PC-Teile untergebracht sind; Anschluss - eine Stelle, an der ein Gerät oder Bauteil verbunden\nwird; Aufbau - die Anordnung und Zusammenarbeit verschiedener Bestandteile.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 6,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Erkläre die Aufgabe des Mainboards. (3 Punkte)\n\nb) Wozu dient ein Computergehäuse? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Erkläre die Aufgabe des Mainboards.\n\nMusterantwort: Das Mainboard ist die zentrale Platine und verbindet wichtige\nComputerbauteile.\n\nb) Wozu dient ein Computergehäuse?\n\nMusterantwort: Das Gehäuse nimmt die inneren Computerteile auf.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 7,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du öffnest gedanklich ein PC-Gehäuse und möchtest die wichtigsten Teile\neinordnen.\n\na) Was ist das Mainboard in dieser Situation? (4 Punkte)\n\nb) Warum sind Verbindungen zwischen Bauteilen nötig? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du öffnest gedanklich ein PC-Gehäuse und möchtest die wichtigsten Teile\neinordnen.\n\na) Was ist das Mainboard in dieser Situation?\n\nMusterantwort: Die zentrale Platine, an der weitere Bauteile angeschlossen\nbeziehungsweise eingesetzt werden.\n\nb) Warum sind Verbindungen zwischen Bauteilen nötig?\n\nMusterantwort: Nur so können die Bauteile zusammenarbeiten und Daten austauschen.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 2,
   "title": "Prozessor und Arbeitsspeicher",
   "text": "Lernabschnitt 2: Prozessor und Arbeitsspeicher\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nDer Prozessor, häufig CPU genannt, führt Rechen- und Verarbeitungsschritte aus. Der\nArbeitsspeicher, kurz RAM, hält Daten bereit, die bei laufenden Arbeiten gerade\ngebraucht werden. Beide Bauteile erfüllen unterschiedliche Aufgaben. Bei der\nNutzung eines Programms arbeitet die CPU mit Daten, während der RAM kurzfristig\nPlatz für benötigte Daten bietet.\n\nGrundbegriffe\nCPU: der Prozessor, der Rechen- und Verarbeitungsschritte ausführt.\n\nRAM: der Arbeitsspeicher für aktuell benötigte Daten.\n\nRechenschritt: eine einzelne Verarbeitung von Daten.\n\nkurzfristig: nur für die aktuelle Nutzung gedacht.\n\nlaufendes Programm: eine Anwendung, die gerade verwendet wird.\n\nVerarbeitung: das Bearbeiten von Daten nach Anweisungen.\n\nSo hängen die Begriffe zusammen\nStell dir vor, du bearbeitest einen Text. Der Computer benötigt währenddessen Daten\ndes geöffneten Programms und deiner Arbeit. Dafür ist der RAM wichtig. Die CPU führt\ndie Rechen- und Verarbeitungsschritte aus, die für die Bedienung nötig sind. Wenn du\ndie Aufgabe von CPU und RAM vergleichst, denke an zwei verschiedene Tätigkeiten:\nrechnen und bearbeiten auf der einen, momentan benötigte Daten bereithalten auf\nder anderen Seite. RAM ist nicht dasselbe wie der langfristige Speicher für abgelegte\nDateien. Diese Unterscheidung ist besonders wichtig, weil beide im Alltag oft nur\nSpeicher genannt werden.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 8,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „RAM“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Anwendung, die gerade verwendet wird"
      },
      {
       "id": "B",
       "label": "B) eine einzelne Verarbeitung von Daten"
      },
      {
       "id": "C",
       "label": "C) der Arbeitsspeicher für aktuell benötigte Daten"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) der Arbeitsspeicher für aktuell benötigte Daten\n\nBegründung: Das ist die im Text erklärte Bedeutung von RAM."
    },
    {
     "id": 9,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Die CPU übernimmt Verarbeitungsschritte."
      },
      {
       "id": "B",
       "label": "B) RAM hält gerade benötigte Daten bereit."
      },
      {
       "id": "C",
       "label": "C) RAM ist der Name für den Bildschirm."
      },
      {
       "id": "D",
       "label": "D) CPU und RAM sind exakt dasselbe Bauteil."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "B"
     ],
     "solution": "Richtig sind: A) Die CPU übernimmt Verarbeitungsschritte. / B) RAM hält gerade benötigte\nDaten bereit.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 10,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "CPU bedeutet: der Prozessor, der Rechen- und Verarbeitungsschritte ausführt.",
      "RAM bedeutet: nur für die aktuelle Nutzung gedacht.",
      "laufendes Programm bedeutet: eine Anwendung, die gerade verwendet wird.",
      "kurzfristig bedeutet: eine einzelne Verarbeitung von Daten."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: CPU bedeutet: der Prozessor, der Rechen- und Verarbeitungsschritte ausführt.\n\n2. Falsch: RAM bedeutet: nur für die aktuelle Nutzung gedacht.\n\n3. Richtig: laufendes Programm bedeutet: eine Anwendung, die gerade verwendet wird.\n\n4. Falsch: kurzfristig bedeutet: eine einzelne Verarbeitung von Daten.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 11,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "CPU",
       "label": "CPU"
      },
      {
       "id": "RAM",
       "label": "RAM"
      },
      {
       "id": "Rechenschritt",
       "label": "Rechenschritt"
      },
      {
       "id": "kurzfristig",
       "label": "kurzfristig"
      },
      {
       "id": "laufendes Programm",
       "label": "laufendes Programm"
      },
      {
       "id": "Verarbeitung",
       "label": "Verarbeitung"
      }
     ],
     "items": [
      "… - Begriff für: eine einzelne Verarbeitung von Daten",
      "… - Begriff für: eine Anwendung, die gerade verwendet wird",
      "… - Begriff für: der Arbeitsspeicher für aktuell benötigte Daten",
      "… - Begriff für: das Bearbeiten von Daten nach Anweisungen"
     ],
     "answers": [
      "Rechenschritt",
      "laufendes Programm",
      "RAM",
      "Verarbeitung"
     ],
     "solution": "Einzutragen sind: 1. Rechenschritt; 2. laufendes Programm; 3. RAM; 4. Verarbeitung.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 12,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) nur für die aktuelle Nutzung gedacht"
      },
      {
       "id": "B",
       "label": "B) der Prozessor, der Rechen- und Verarbeitungsschritte ausführt"
      },
      {
       "id": "C",
       "label": "C) das Bearbeiten von Daten nach Anweisungen"
      },
      {
       "id": "D",
       "label": "D) der Arbeitsspeicher für aktuell benötigte Daten"
      }
     ],
     "items": [
      "CPU: …",
      "RAM: …",
      "kurzfristig: …",
      "Verarbeitung: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: CPU - der Prozessor, der Rechen- und Verarbeitungsschritte ausführt; RAM - der\nArbeitsspeicher für aktuell benötigte Daten; kurzfristig - nur für die aktuelle Nutzung gedacht;\nVerarbeitung - das Bearbeiten von Daten nach Anweisungen.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 13,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Worin unterscheiden sich CPU und RAM? (3 Punkte)\n\nb) Warum ist RAM bei einem geöffneten Programm nützlich? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Worin unterscheiden sich CPU und RAM?\n\nMusterantwort: Die CPU verarbeitet Daten; RAM hält Daten bereit, die gerade benötigt\nwerden.\n\nb) Warum ist RAM bei einem geöffneten Programm nützlich?\n\nMusterantwort: Der Arbeitsspeicher hält Daten bereit, mit denen das laufende Programm\narbeitet.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 14,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Ein Schreibprogramm ist geöffnet und du bearbeitest einen Text.\n\na) Welches Bauteil führt Verarbeitungsschritte aus? (4 Punkte)\n\nb) Welches Bauteil hält momentan benötigte Daten bereit? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Ein Schreibprogramm ist geöffnet und du bearbeitest einen Text.\n\na) Welches Bauteil führt Verarbeitungsschritte aus?\n\nMusterantwort: Die CPU übernimmt die Verarbeitung.\n\nb) Welches Bauteil hält momentan benötigte Daten bereit?\n\nMusterantwort: Der RAM hält die gerade benötigten Daten bereit.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 3,
   "title": "SSD und HDD: Daten aufbewahren",
   "text": "Lernabschnitt 3: SSD und HDD: Daten aufbewahren\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nFür Dateien, die du später wieder öffnen möchtest, braucht ein Computer dauerhaften\nSpeicher. Zwei wichtige Arten sind SSD und HDD. Beide dienen dazu, Daten auch\nnach dem Ausschalten aufzubewahren. Eine SSD speichert Daten ohne bewegliche\nMagnetscheiben. Eine HDD nutzt sich drehende magnetische Scheiben. Deshalb\nunterscheiden sich die Techniken, obwohl sie denselben Grundzweck haben.\n\nGrundbegriffe\nSSD: ein dauerhaftes Speicherlaufwerk ohne drehende Magnetscheiben.\n\nHDD: ein dauerhaftes Speicherlaufwerk mit drehenden Magnetscheiben.\n\ndauerhaft: Daten bleiben nach dem Ausschalten gespeichert.\n\nDatei: eine gespeicherte Einheit mit Informationen.\n\nSpeicherlaufwerk: ein Bauteil zum Aufbewahren von Dateien.\n\nUnterschied: SSD und HDD verwenden verschiedene Speichertechniken.\n\nSo hängen die Begriffe zusammen\nWenn du einen Text speicherst, soll er nach dem nächsten Start noch vorhanden sein.\nDafür reicht der Arbeitsspeicher nicht aus: Er ist für aktuell benötigte Daten zuständig.\nEin Speicherlaufwerk wie SSD oder HDD bewahrt gespeicherte Dateien langfristig auf.\nSSDs sind im Alltag häufig schneller als HDDs, HDDs können für das Aufbewahren\ngroßer Datenmengen verwendet werden. Für die Grundkenntnisse ist entscheidend,\ndass beide Laufwerke dauerhaften Speicher anbieten, während RAM etwas anderes\nist. Beschreibe außerdem die beiden Bauarten, statt nur die Abkürzungen auswendig\nzu lernen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 15,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „dauerhaft“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Daten bleiben nach dem Ausschalten gespeichert"
      },
      {
       "id": "B",
       "label": "B) SSD und HDD verwenden verschiedene Speichertechniken"
      },
      {
       "id": "C",
       "label": "C) eine gespeicherte Einheit mit Informationen"
      }
     ],
     "items": [],
     "answers": [
      "A"
     ],
     "solution": "Richtig: A) Daten bleiben nach dem Ausschalten gespeichert\n\nBegründung: Das ist die im Text erklärte Bedeutung von dauerhaft."
    },
    {
     "id": 16,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Eine SSD speichert Daten nur, solange der Computer eingeschaltet ist."
      },
      {
       "id": "B",
       "label": "B) RAM und HDD haben genau dieselbe Aufgabe."
      },
      {
       "id": "C",
       "label": "C) Eine HDD verwendet sich drehende magnetische Scheiben."
      },
      {
       "id": "D",
       "label": "D) Sowohl SSD als auch HDD können Dateien dauerhaft speichern."
      }
     ],
     "items": [],
     "answers": [
      "C",
      "D"
     ],
     "solution": "Richtig sind: C) Eine HDD verwendet sich drehende magnetische Scheiben. / D) Sowohl SSD\nals auch HDD können Dateien dauerhaft speichern.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 17,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "SSD bedeutet: ein dauerhaftes Speicherlaufwerk ohne drehende Magnetscheiben.",
      "HDD bedeutet: eine gespeicherte Einheit mit Informationen.",
      "Speicherlaufwerk bedeutet: ein Bauteil zum Aufbewahren von Dateien.",
      "Datei bedeutet: Daten bleiben nach dem Ausschalten gespeichert."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: SSD bedeutet: ein dauerhaftes Speicherlaufwerk ohne drehende\nMagnetscheiben.\n\n2. Falsch: HDD bedeutet: eine gespeicherte Einheit mit Informationen.\n\n3. Richtig: Speicherlaufwerk bedeutet: ein Bauteil zum Aufbewahren von Dateien.\n\n4. Falsch: Datei bedeutet: Daten bleiben nach dem Ausschalten gespeichert.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 18,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "SSD",
       "label": "SSD"
      },
      {
       "id": "HDD",
       "label": "HDD"
      },
      {
       "id": "dauerhaft",
       "label": "dauerhaft"
      },
      {
       "id": "Datei",
       "label": "Datei"
      },
      {
       "id": "Speicherlaufwerk",
       "label": "Speicherlaufwerk"
      },
      {
       "id": "Unterschied",
       "label": "Unterschied"
      }
     ],
     "items": [
      "… - Begriff für: Daten bleiben nach dem Ausschalten gespeichert",
      "… - Begriff für: ein Bauteil zum Aufbewahren von Dateien",
      "… - Begriff für: ein dauerhaftes Speicherlaufwerk mit drehenden Magnetscheiben",
      "… - Begriff für: SSD und HDD verwenden verschiedene Speichertechniken"
     ],
     "answers": [
      "dauerhaft",
      "Speicherlaufwerk",
      "HDD",
      "Unterschied"
     ],
     "solution": "Einzutragen sind: 1. dauerhaft; 2. Speicherlaufwerk; 3. HDD; 4. Unterschied.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 19,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) eine gespeicherte Einheit mit Informationen"
      },
      {
       "id": "B",
       "label": "B) ein dauerhaftes Speicherlaufwerk ohne drehende Magnetscheiben"
      },
      {
       "id": "C",
       "label": "C) SSD und HDD verwenden verschiedene Speichertechniken"
      },
      {
       "id": "D",
       "label": "D) ein dauerhaftes Speicherlaufwerk mit drehenden Magnetscheiben"
      }
     ],
     "items": [
      "SSD: …",
      "HDD: …",
      "Datei: …",
      "Unterschied: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: SSD - ein dauerhaftes Speicherlaufwerk ohne drehende Magnetscheiben; HDD - ein\ndauerhaftes Speicherlaufwerk mit drehenden Magnetscheiben; Datei - eine gespeicherte Einheit mit\nInformationen; Unterschied - SSD und HDD verwenden verschiedene Speichertechniken.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 20,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Welchen gemeinsamen Zweck haben SSD und HDD? (3 Punkte)\n\nb) Erkläre den technischen Grundunterschied zwischen SSD und HDD. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Welchen gemeinsamen Zweck haben SSD und HDD?\n\nMusterantwort: Beide bewahren Dateien auch nach dem Ausschalten des Computers auf.\n\nb) Erkläre den technischen Grundunterschied zwischen SSD und HDD.\n\nMusterantwort: Die SSD hat keine drehenden Magnetscheiben, die HDD arbeitet mit\ndrehenden magnetischen Scheiben.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 21,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du speicherst dein fertiges Arbeitsblatt und schaltest den PC aus.\n\na) Auf welchem Bauteiltyp soll das Arbeitsblatt liegen? (4 Punkte)\n\nb) Warum ist RAM für die dauerhafte Ablage nicht passend? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du speicherst dein fertiges Arbeitsblatt und schaltest den PC aus.\n\na) Auf welchem Bauteiltyp soll das Arbeitsblatt liegen?\n\nMusterantwort: Auf einem dauerhaften Speicherlaufwerk, zum Beispiel SSD oder HDD.\n\nb) Warum ist RAM für die dauerhafte Ablage nicht passend?\n\nMusterantwort: RAM dient dazu, Daten während der laufenden Nutzung bereitzuhalten,\nnicht der dauerhaften Ablage.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 4,
   "title": "Grafikkarte und Netzteil",
   "text": "Lernabschnitt 4: Grafikkarte und Netzteil\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nDie Grafikkarte übernimmt Aufgaben rund um die Darstellung von Bildern. Häufig wird\nder dazugehörige Grafikprozessor GPU genannt. Das Netzteil ist für die\nStromversorgung der Computerbauteile zuständig. Beide Teile sind wichtig, haben\naber ganz verschiedene Aufgaben. Die Grafikkarte hilft bei der Bilddarstellung, das\nNetzteil versorgt die Computerteile mit elektrischer Energie.\n\nGrundbegriffe\nGrafikkarte: ein Bauteil für die Verarbeitung und Ausgabe von Bilddaten.\n\nGPU: der Grafikprozessor für Berechnungen rund um Bilder.\n\nNetzteil: das Bauteil, das die PC-Komponenten mit Strom versorgt.\n\nStromversorgung: die Bereitstellung elektrischer Energie.\n\nBilddarstellung: das Sichtbarmachen von Bildern und grafischen Inhalten.\n\nAufgabentrennung: verschiedene Bauteile übernehmen unterschiedliche Aufgaben.\n\nSo hängen die Begriffe zusammen\nWenn du einen Inhalt auf dem Bildschirm ansiehst, werden dazu Bilddaten\nverarbeitet. Die Grafikkarte beziehungsweise die GPU übernimmt dafür Aufgaben.\nDamit ein Computer überhaupt arbeiten kann, müssen seine Teile versorgt werden.\nDas erledigt das Netzteil. Eine gute Merkhilfe ist die Frage: Geht es um Bilder oder um\nStrom? Bilder weisen auf Grafikkarte und GPU hin, Strom auf das Netzteil. Das Netzteil\nerstellt keine Texte und die GPU ersetzt nicht die Stromversorgung. Auch hier gilt,\ndass mehrere spezialisierte Teile zusammen den gesamten Computer bilden.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 22,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Stromversorgung“ richtig? Kreuze\ngenau ein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) das Sichtbarmachen von Bildern und grafischen Inhalten"
      },
      {
       "id": "B",
       "label": "B) ein Bauteil für die Verarbeitung und Ausgabe von Bilddaten"
      },
      {
       "id": "C",
       "label": "C) die Bereitstellung elektrischer Energie"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) die Bereitstellung elektrischer Energie\n\nBegründung: Das ist die im Text erklärte Bedeutung von Stromversorgung."
    },
    {
     "id": 23,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Die GPU verarbeitet Aufgaben rund um Bilder."
      },
      {
       "id": "B",
       "label": "B) Eine Grafikkarte ersetzt die Stromversorgung des Computers."
      },
      {
       "id": "C",
       "label": "C) Das Netzteil versorgt die PC-Teile mit Strom."
      },
      {
       "id": "D",
       "label": "D) Das Netzteil ist das gleiche Bauteil wie die Maus."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Die GPU verarbeitet Aufgaben rund um Bilder. / C) Das Netzteil versorgt die\nPC-Teile mit Strom.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 24,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Grafikkarte bedeutet: ein Bauteil für die Verarbeitung und Ausgabe von Bilddaten.",
      "GPU bedeutet: die Bereitstellung elektrischer Energie.",
      "Bilddarstellung bedeutet: das Sichtbarmachen von Bildern und grafischen Inhalten.",
      "Stromversorgung bedeutet: das Bauteil, das die PC-Komponenten mit Strom versorgt."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Grafikkarte bedeutet: ein Bauteil für die Verarbeitung und Ausgabe von\nBilddaten.\n\n2. Falsch: GPU bedeutet: die Bereitstellung elektrischer Energie.\n\n3. Richtig: Bilddarstellung bedeutet: das Sichtbarmachen von Bildern und grafischen\nInhalten.\n\n4. Falsch: Stromversorgung bedeutet: das Bauteil, das die PC-Komponenten mit Strom\nversorgt.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 25,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Grafikkarte",
       "label": "Grafikkarte"
      },
      {
       "id": "GPU",
       "label": "GPU"
      },
      {
       "id": "Netzteil",
       "label": "Netzteil"
      },
      {
       "id": "Stromversorgung",
       "label": "Stromversorgung"
      },
      {
       "id": "Bilddarstellung",
       "label": "Bilddarstellung"
      },
      {
       "id": "Aufgabentrennung",
       "label": "Aufgabentrennung"
      }
     ],
     "items": [
      "… - Begriff für: das Bauteil, das die PC-Komponenten mit Strom versorgt",
      "… - Begriff für: das Sichtbarmachen von Bildern und grafischen Inhalten",
      "… - Begriff für: der Grafikprozessor für Berechnungen rund um Bilder",
      "… - Begriff für: verschiedene Bauteile übernehmen unterschiedliche Aufgaben"
     ],
     "answers": [
      "Netzteil",
      "Bilddarstellung",
      "GPU",
      "Aufgabentrennung"
     ],
     "solution": "Einzutragen sind: 1. Netzteil; 2. Bilddarstellung; 3. GPU; 4. Aufgabentrennung.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 26,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) die Bereitstellung elektrischer Energie"
      },
      {
       "id": "B",
       "label": "B) ein Bauteil für die Verarbeitung und Ausgabe von Bilddaten"
      },
      {
       "id": "C",
       "label": "C) verschiedene Bauteile übernehmen unterschiedliche Aufgaben"
      },
      {
       "id": "D",
       "label": "D) der Grafikprozessor für Berechnungen rund um Bilder"
      }
     ],
     "items": [
      "Grafikkarte: …",
      "GPU: …",
      "Stromversorgung: …",
      "Aufgabentrennung: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Grafikkarte - ein Bauteil für die Verarbeitung und Ausgabe von Bilddaten; GPU - der\nGrafikprozessor für Berechnungen rund um Bilder; Stromversorgung - die Bereitstellung elektrischer\nEnergie; Aufgabentrennung - verschiedene Bauteile übernehmen unterschiedliche Aufgaben.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 27,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Welche Aufgaben haben Grafikkarte beziehungsweise GPU? (3 Punkte)\n\nb) Warum benötigt ein PC ein Netzteil? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Welche Aufgaben haben Grafikkarte beziehungsweise GPU?\n\nMusterantwort: Sie unterstützen die Verarbeitung und Darstellung von Bilddaten.\n\nb) Warum benötigt ein PC ein Netzteil?\n\nMusterantwort: Das Netzteil stellt die elektrische Energie für die PC-Bauteile bereit.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 28,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Ein Computer soll Bilder auf dem Monitor darstellen und alle inneren\nBauteile betreiben.\n\na) Welcher Bereich ist für die Bildverarbeitung zuständig? (4 Punkte)\n\nb) Welches Bauteil stellt die nötige Energie bereit? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Ein Computer soll Bilder auf dem Monitor darstellen und alle inneren Bauteile\nbetreiben.\n\na) Welcher Bereich ist für die Bildverarbeitung zuständig?\n\nMusterantwort: Die Grafikkarte beziehungsweise die GPU.\n\nb) Welches Bauteil stellt die nötige Energie bereit?\n\nMusterantwort: Das Netzteil versorgt die Teile mit Strom.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 5,
   "title": "Kühlung, Anschlüsse und Zusammenspiel",
   "text": "Lernabschnitt 5: Kühlung, Anschlüsse und\nZusammenspiel\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nComputerbauteile können während des Betriebs warm werden. Eine Kühlung hilft,\nWärme abzuführen. Anschlüsse ermöglichen die Verbindung zu anderen Geräten, zum\nBeispiel zu Tastatur oder Bildschirm. Damit aus einzelnen Teilen ein nutzbarer\nComputer wird, müssen sie zusammenarbeiten: Strom, Verarbeitung, momentan\nbenötigte Daten, dauerhafter Speicher und Ausgabe erfüllen unterschiedliche Rollen.\n\nGrundbegriffe\nKühlung: das Abführen von Wärme von Computerbauteilen.\n\nLüfter: ein Bauteil, das Luft zur Kühlung bewegt.\n\nAnschluss: eine Verbindungsmöglichkeit für ein Gerät.\n\nZusammenspiel: mehrere PC-Teile erfüllen gemeinsam eine Aufgabe.\n\nSpeicherung: das Aufbewahren von Dateien auf SSD oder HDD.\n\nAusgabe: das Bereitstellen eines Ergebnisses für den Menschen.\n\nSo hängen die Begriffe zusammen\nEin einfaches Beispiel ist das Öffnen eines gespeicherten Textes. Die Datei liegt auf\neinem Speicherlaufwerk. Während sie verwendet wird, werden passende Daten im\nRAM bereitgehalten. Die CPU übernimmt Verarbeitungsschritte und der Bildschirm\nzeigt ein Ergebnis an. Das Netzteil liefert die Energie; eine Kühlung hilft bei der\nWärmeabfuhr. Geräte können über passende Anschlüsse verbunden sein. Keine dieser\nKomponenten übernimmt alle Aufgaben allein. Wer Hardware versteht, sollte deshalb\nnicht nur Bauteile nennen, sondern erklären können, welche Teilaufgabe jedes Bauteil\nbei einer normalen Tätigkeit übernimmt.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 29,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Speicherung“ richtig? Kreuze genau\nein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Bauteil, das Luft zur Kühlung bewegt"
      },
      {
       "id": "B",
       "label": "B) das Aufbewahren von Dateien auf SSD oder HDD"
      },
      {
       "id": "C",
       "label": "C) das Bereitstellen eines Ergebnisses für den Menschen"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) das Aufbewahren von Dateien auf SSD oder HDD\n\nBegründung: Das ist die im Text erklärte Bedeutung von Speicherung."
    },
    {
     "id": 30,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Kühlung führt Wärme von Bauteilen ab."
      },
      {
       "id": "B",
       "label": "B) Ein Anschluss kann niemals zwei Geräte verbinden."
      },
      {
       "id": "C",
       "label": "C) Mehrere Computerkomponenten arbeiten bei einer Aufgabe zusammen."
      },
      {
       "id": "D",
       "label": "D) Ein Lüfter speichert alle Dateien dauerhaft."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Kühlung führt Wärme von Bauteilen ab. / C) Mehrere Computerkomponenten\narbeiten bei einer Aufgabe zusammen.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 31,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Kühlung bedeutet: das Abführen von Wärme von Computerbauteilen.",
      "Lüfter bedeutet: mehrere PC-Teile erfüllen gemeinsam eine Aufgabe.",
      "Speicherung bedeutet: das Aufbewahren von Dateien auf SSD oder HDD.",
      "Zusammenspiel bedeutet: eine Verbindungsmöglichkeit für ein Gerät."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Kühlung bedeutet: das Abführen von Wärme von Computerbauteilen.\n\n2. Falsch: Lüfter bedeutet: mehrere PC-Teile erfüllen gemeinsam eine Aufgabe.\n\n3. Richtig: Speicherung bedeutet: das Aufbewahren von Dateien auf SSD oder HDD.\n\n4. Falsch: Zusammenspiel bedeutet: eine Verbindungsmöglichkeit für ein Gerät.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 32,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Kühlung",
       "label": "Kühlung"
      },
      {
       "id": "Lüfter",
       "label": "Lüfter"
      },
      {
       "id": "Anschluss",
       "label": "Anschluss"
      },
      {
       "id": "Zusammenspiel",
       "label": "Zusammenspiel"
      },
      {
       "id": "Speicherung",
       "label": "Speicherung"
      },
      {
       "id": "Ausgabe",
       "label": "Ausgabe"
      }
     ],
     "items": [
      "… - Begriff für: eine Verbindungsmöglichkeit für ein Gerät",
      "… - Begriff für: das Aufbewahren von Dateien auf SSD oder HDD",
      "… - Begriff für: ein Bauteil, das Luft zur Kühlung bewegt",
      "… - Begriff für: das Bereitstellen eines Ergebnisses für den Menschen"
     ],
     "answers": [
      "Anschluss",
      "Speicherung",
      "Lüfter",
      "Ausgabe"
     ],
     "solution": "Einzutragen sind: 1. Anschluss; 2. Speicherung; 3. Lüfter; 4. Ausgabe.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 33,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) mehrere PC-Teile erfüllen gemeinsam eine Aufgabe"
      },
      {
       "id": "B",
       "label": "B) das Abführen von Wärme von Computerbauteilen"
      },
      {
       "id": "C",
       "label": "C) das Bereitstellen eines Ergebnisses für den Menschen"
      },
      {
       "id": "D",
       "label": "D) ein Bauteil, das Luft zur Kühlung bewegt"
      }
     ],
     "items": [
      "Kühlung: …",
      "Lüfter: …",
      "Zusammenspiel: …",
      "Ausgabe: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Kühlung - das Abführen von Wärme von Computerbauteilen; Lüfter - ein Bauteil,\ndas Luft zur Kühlung bewegt; Zusammenspiel - mehrere PC-Teile erfüllen gemeinsam eine Aufgabe;\nAusgabe - das Bereitstellen eines Ergebnisses für den Menschen.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 34,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Warum ist Kühlung für Computer sinnvoll? (3 Punkte)\n\nb) Nenne drei unterschiedliche Aufgaben von Computerkomponenten. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Warum ist Kühlung für Computer sinnvoll?\n\nMusterantwort: Sie hilft, entstehende Wärme von Bauteilen abzuführen.\n\nb) Nenne drei unterschiedliche Aufgaben von Computerkomponenten.\n\nMusterantwort: Zum Beispiel Stromversorgung durch das Netzteil, Verarbeitung durch CPU\nund dauerhafte Ablage durch SSD oder HDD.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 35,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du öffnest einen gespeicherten Text, bearbeitest ihn und liest ihn auf dem\nBildschirm.\n\na) Welche Rollen spielen Speicherlaufwerk, RAM und CPU? (4 Punkte)\n\nb) Welche Rollen haben Bildschirm, Netzteil und Kühlung? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du öffnest einen gespeicherten Text, bearbeitest ihn und liest ihn auf dem\nBildschirm.\n\na) Welche Rollen spielen Speicherlaufwerk, RAM und CPU?\n\nMusterantwort: Das Laufwerk bewahrt die Datei auf; RAM hält aktuelle Daten bereit; CPU\nverarbeitet Daten.\n\nb) Welche Rollen haben Bildschirm, Netzteil und Kühlung?\n\nMusterantwort: Der Bildschirm zeigt das Ergebnis, das Netzteil liefert Strom und die Kühlung\nführt Wärme ab.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  }
 ]
}
"""########,
########"""
{
 "id": 3,
 "title": "Betriebssysteme und Programme",
 "sections": [
  {
   "id": 1,
   "title": "Betriebssysteme: Windows und Linux",
   "text": "Lernabschnitt 1: Betriebssysteme: Windows und\nLinux\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Betriebssystem ist die grundlegende Software, die einen Computer nutzbar\nmacht. Es verwaltet wichtige Abläufe und stellt eine Umgebung bereit, in der\nMenschen Programme verwenden können. Bekannte Beispiele sind Windows und\nLinux. Beide sind Betriebssysteme, auch wenn sie unterschiedlich aussehen und\nbedient werden können. Für den Einstieg ist ihre gemeinsame Aufgabe wichtiger als\neinzelne Schaltflächen.\n\nGrundbegriffe\nBetriebssystem: grundlegende Software für die Nutzung des Computers.\n\nWindows: ein Beispiel für ein Betriebssystem.\n\nLinux: ein weiteres Beispiel für ein Betriebssystem.\n\nProgrammstart: das Öffnen einer Anwendung zur Nutzung.\n\nBedienoberfläche: der sichtbare Bereich zum Bedienen des Computers.\n\nGrundfunktion: eine wichtige Aufgabe, die eine Software übernimmt.\n\nSo hängen die Begriffe zusammen\nWenn du einen Computer benutzt, klickst du häufig auf sichtbare Elemente der\nBedienoberfläche. Dahinter sorgt das Betriebssystem dafür, dass Programme\ngestartet und grundlegende Gerätefunktionen genutzt werden können. Ein\nBetriebssystem ist nicht mit einem einzelnen Schreibprogramm gleichzusetzen. Das\nSchreibprogramm erfüllt eine konkrete Aufgabe, das Betriebssystem bildet die\nallgemeine Grundlage. Auch die Namen Windows und Linux sind keine Bauteile,\nsondern Bezeichnungen für Software. Du kannst beide als unterschiedliche Wege\nansehen, einen Computer für die tägliche Arbeit zu bedienen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 1,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Betriebssystem“ richtig? Kreuze\ngenau ein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Beispiel für ein Betriebssystem"
      },
      {
       "id": "B",
       "label": "B) grundlegende Software für die Nutzung des Computers"
      },
      {
       "id": "C",
       "label": "C) das Öffnen einer Anwendung zur Nutzung"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) grundlegende Software für die Nutzung des Computers\n\nBegründung: Das ist die im Text erklärte Bedeutung von Betriebssystem."
    },
    {
     "id": 2,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein Betriebssystem ist nur ein Bildschirm."
      },
      {
       "id": "B",
       "label": "B) Windows ist ein Betriebssystem."
      },
      {
       "id": "C",
       "label": "C) Windows und Linux sind ausschließlich Namen von Tastaturen."
      },
      {
       "id": "D",
       "label": "D) Linux kann als Betriebssystem verwendet werden."
      }
     ],
     "items": [],
     "answers": [
      "B",
      "D"
     ],
     "solution": "Richtig sind: B) Windows ist ein Betriebssystem. / D) Linux kann als Betriebssystem\nverwendet werden.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 3,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Betriebssystem bedeutet: grundlegende Software für die Nutzung des Computers.",
      "Windows bedeutet: das Öffnen einer Anwendung zur Nutzung.",
      "Bedienoberfläche bedeutet: der sichtbare Bereich zum Bedienen des Computers.",
      "Programmstart bedeutet: ein weiteres Beispiel für ein Betriebssystem."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Betriebssystem bedeutet: grundlegende Software für die Nutzung des\nComputers.\n\n2. Falsch: Windows bedeutet: das Öffnen einer Anwendung zur Nutzung.\n\n3. Richtig: Bedienoberfläche bedeutet: der sichtbare Bereich zum Bedienen des Computers.\n\n4. Falsch: Programmstart bedeutet: ein weiteres Beispiel für ein Betriebssystem.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 4,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Betriebssystem",
       "label": "Betriebssystem"
      },
      {
       "id": "Windows",
       "label": "Windows"
      },
      {
       "id": "Linux",
       "label": "Linux"
      },
      {
       "id": "Programmstart",
       "label": "Programmstart"
      },
      {
       "id": "Bedienoberfläche",
       "label": "Bedienoberfläche"
      },
      {
       "id": "Grundfunktion",
       "label": "Grundfunktion"
      }
     ],
     "items": [
      "… - Begriff für: ein weiteres Beispiel für ein Betriebssystem",
      "… - Begriff für: der sichtbare Bereich zum Bedienen des Computers",
      "… - Begriff für: ein Beispiel für ein Betriebssystem",
      "… - Begriff für: eine wichtige Aufgabe, die eine Software übernimmt"
     ],
     "answers": [
      "Linux",
      "Bedienoberfläche",
      "Windows",
      "Grundfunktion"
     ],
     "solution": "Einzutragen sind: 1. Linux; 2. Bedienoberfläche; 3. Windows; 4. Grundfunktion.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 5,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) das Öffnen einer Anwendung zur Nutzung"
      },
      {
       "id": "B",
       "label": "B) grundlegende Software für die Nutzung des Computers"
      },
      {
       "id": "C",
       "label": "C) eine wichtige Aufgabe, die eine Software übernimmt"
      },
      {
       "id": "D",
       "label": "D) ein Beispiel für ein Betriebssystem"
      }
     ],
     "items": [
      "Betriebssystem: …",
      "Windows: …",
      "Programmstart: …",
      "Grundfunktion: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Betriebssystem - grundlegende Software für die Nutzung des Computers; Windows\n- ein Beispiel für ein Betriebssystem; Programmstart - das Öffnen einer Anwendung zur Nutzung;\nGrundfunktion - eine wichtige Aufgabe, die eine Software übernimmt.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 6,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Was versteht man unter einem Betriebssystem? (3 Punkte)\n\nb) Nenne zwei Betriebssysteme aus dem Erklärungstext. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Was versteht man unter einem Betriebssystem?\n\nMusterantwort: Es ist die grundlegende Software, die die Nutzung eines Computers und\nanderer Programme ermöglicht.\n\nb) Nenne zwei Betriebssysteme aus dem Erklärungstext.\n\nMusterantwort: Windows und Linux.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 7,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Auf einem Computer siehst du eine Bedienoberfläche und öffnest ein\nSchreibprogramm.\n\na) Welche Softwareart stellt die grundlegende Umgebung bereit? (4 Punkte)\n\nb) Was ist der Unterschied zum Schreibprogramm? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Auf einem Computer siehst du eine Bedienoberfläche und öffnest ein\nSchreibprogramm.\n\na) Welche Softwareart stellt die grundlegende Umgebung bereit?\n\nMusterantwort: Das Betriebssystem stellt die Bedienumgebung bereit.\n\nb) Was ist der Unterschied zum Schreibprogramm?\n\nMusterantwort: Das Betriebssystem ermöglicht die grundlegende Nutzung; das\nSchreibprogramm dient speziell dem Schreiben.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 2,
   "title": "Aufgaben eines Betriebssystems",
   "text": "Lernabschnitt 2: Aufgaben eines Betriebssystems\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Betriebssystem übernimmt mehrere Grundaufgaben, damit der Computer gut\nbedient werden kann. Es ermöglicht den Start von Anwendungen, verwaltet Dateien\nund stellt Funktionen für die Bedienung von Geräten bereit. Wenn du etwas öffnest\noder speicherst, arbeiten das verwendete Programm und das Betriebssystem\nzusammen. Deshalb ist ein Betriebssystem im Alltag meist im Hintergrund beteiligt.\n\nGrundbegriffe\nVerwaltung: das Ordnen und Bereitstellen benötigter Dinge.\n\nProgrammstart: das Bereitstellen einer Anwendung zur Benutzung.\n\nDateiverwaltung: das Ordnen, Finden und Speichern von Dateien.\n\nGerätenutzung: das Verwenden angeschlossener Computergeräte.\n\nBedienung: die Eingaben und Handlungen einer Person am Computer.\n\nZusammenarbeit: Programme und Betriebssystem erfüllen gemeinsam eine\nAufgabe.\n\nSo hängen die Begriffe zusammen\nStell dir vor, du möchtest einen gespeicherten Text bearbeiten. Du findest zunächst\ndie Datei, öffnest sie und nutzt anschließend ein Programm. Für das Auffinden und\nSpeichern sind Funktionen des Betriebssystems hilfreich. Für die konkrete\nTextbearbeitung benötigst du dagegen eine Anwendung. Das Betriebssystem ist also\nnicht einfach für alles zuständig. Es stellt grundlegende Möglichkeiten bereit, die\neinzelne Programme verwenden. Beim Zuordnen hilft folgende Frage: Ist es eine\nallgemeine Aufgabe des Computers oder eine spezielle Tätigkeit mit einem\nbestimmten Programm?\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 8,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Programmstart“ richtig? Kreuze genau\nein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) die Eingaben und Handlungen einer Person am Computer"
      },
      {
       "id": "B",
       "label": "B) das Ordnen, Finden und Speichern von Dateien"
      },
      {
       "id": "C",
       "label": "C) das Bereitstellen einer Anwendung zur Benutzung"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) das Bereitstellen einer Anwendung zur Benutzung\n\nBegründung: Das ist die im Text erklärte Bedeutung von Programmstart."
    },
    {
     "id": 9,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein Betriebssystem hilft bei der Verwaltung von Dateien."
      },
      {
       "id": "B",
       "label": "B) Es stellt Grundfunktionen zum Nutzen von Geräten bereit."
      },
      {
       "id": "C",
       "label": "C) Ein Betriebssystem hat mit gestarteten Anwendungen nichts zu tun."
      },
      {
       "id": "D",
       "label": "D) Eine Dateiverwaltung kann keinerlei Dateien finden."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "B"
     ],
     "solution": "Richtig sind: A) Ein Betriebssystem hilft bei der Verwaltung von Dateien. / B) Es stellt\nGrundfunktionen zum Nutzen von Geräten bereit.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 10,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Verwaltung bedeutet: das Ordnen und Bereitstellen benötigter Dinge.",
      "Programmstart bedeutet: das Verwenden angeschlossener Computergeräte.",
      "Bedienung bedeutet: die Eingaben und Handlungen einer Person am Computer.",
      "Gerätenutzung bedeutet: das Ordnen, Finden und Speichern von Dateien."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Verwaltung bedeutet: das Ordnen und Bereitstellen benötigter Dinge.\n\n2. Falsch: Programmstart bedeutet: das Verwenden angeschlossener Computergeräte.\n\n3. Richtig: Bedienung bedeutet: die Eingaben und Handlungen einer Person am Computer.\n\n4. Falsch: Gerätenutzung bedeutet: das Ordnen, Finden und Speichern von Dateien.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 11,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Verwaltung",
       "label": "Verwaltung"
      },
      {
       "id": "Programmstart",
       "label": "Programmstart"
      },
      {
       "id": "Dateiverwaltung",
       "label": "Dateiverwaltung"
      },
      {
       "id": "Gerätenutzung",
       "label": "Gerätenutzung"
      },
      {
       "id": "Bedienung",
       "label": "Bedienung"
      },
      {
       "id": "Zusammenarbeit",
       "label": "Zusammenarbeit"
      }
     ],
     "items": [
      "… - Begriff für: das Ordnen, Finden und Speichern von Dateien",
      "… - Begriff für: die Eingaben und Handlungen einer Person am Computer",
      "… - Begriff für: das Bereitstellen einer Anwendung zur Benutzung",
      "… - Begriff für: Programme und Betriebssystem erfüllen gemeinsam eine Aufgabe"
     ],
     "answers": [
      "Dateiverwaltung",
      "Bedienung",
      "Programmstart",
      "Zusammenarbeit"
     ],
     "solution": "Einzutragen sind: 1. Dateiverwaltung; 2. Bedienung; 3. Programmstart; 4. Zusammenarbeit.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 12,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) das Verwenden angeschlossener Computergeräte"
      },
      {
       "id": "B",
       "label": "B) das Ordnen und Bereitstellen benötigter Dinge"
      },
      {
       "id": "C",
       "label": "C) Programme und Betriebssystem erfüllen gemeinsam eine Aufgabe"
      },
      {
       "id": "D",
       "label": "D) das Bereitstellen einer Anwendung zur Benutzung"
      }
     ],
     "items": [
      "Verwaltung: …",
      "Programmstart: …",
      "Gerätenutzung: …",
      "Zusammenarbeit: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Verwaltung - das Ordnen und Bereitstellen benötigter Dinge; Programmstart - das\nBereitstellen einer Anwendung zur Benutzung; Gerätenutzung - das Verwenden angeschlossener\nComputergeräte; Zusammenarbeit - Programme und Betriebssystem erfüllen gemeinsam eine\nAufgabe.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 13,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Nenne drei Aufgaben eines Betriebssystems. (3 Punkte)\n\nb) Warum arbeiten Betriebssystem und Anwendung zusammen? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Nenne drei Aufgaben eines Betriebssystems.\n\nMusterantwort: Zum Beispiel Programme starten, Dateien verwalten und die Gerätenutzung\nermöglichen.\n\nb) Warum arbeiten Betriebssystem und Anwendung zusammen?\n\nMusterantwort: Das Betriebssystem stellt Grundfunktionen bereit, während die Anwendung\neine bestimmte Aufgabe erfüllt.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 14,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du möchtest eine gespeicherte Datei finden und dann in einem Programm\nbearbeiten.\n\na) Welche Aufgabe gehört zur Dateiverwaltung? (4 Punkte)\n\nb) Welche Aufgabe übernimmt das Anwendungsprogramm? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du möchtest eine gespeicherte Datei finden und dann in einem Programm\nbearbeiten.\n\na) Welche Aufgabe gehört zur Dateiverwaltung?\n\nMusterantwort: Die Datei suchen, öffnen oder passend ablegen.\n\nb) Welche Aufgabe übernimmt das Anwendungsprogramm?\n\nMusterantwort: Den konkreten Inhalt der geöffneten Datei bearbeiten.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 3,
   "title": "Programme und Anwendungen",
   "text": "Lernabschnitt 3: Programme und Anwendungen\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Programm enthält Anweisungen für eine Aufgabe. Anwendungen sind Programme,\ndie du für bestimmte Tätigkeiten benutzt. Ein Textprogramm hilft beim Schreiben, ein\nProgramm zum Betrachten von Bildern beim Anschauen von Bildern. Je nach Aufgabe\nnutzt du verschiedene Anwendungen. Diese Programme laufen auf der Grundlage des\nBetriebssystems.\n\nGrundbegriffe\nProgramm: eine Software mit Anweisungen für eine bestimmte Aufgabe.\n\nAnwendung: ein Programm, das Menschen für eine Tätigkeit nutzen.\n\nTextprogramm: eine Anwendung zum Schreiben oder Bearbeiten von Text.\n\nBildbetrachter: eine Anwendung zum Anzeigen von Bildern.\n\nÖffnen: das Bereitstellen einer Datei oder Anwendung zur Nutzung.\n\nSchließen: das Beenden der aktuellen Nutzung einer Anwendung.\n\nSo hängen die Begriffe zusammen\nWenn du schreiben möchtest, wählst du ein Programm, das Texte bearbeiten kann.\nWenn du ein Bild ansehen willst, ist ein Bildbetrachter besser geeignet. Die\nProgramme können auf demselben Computer genutzt werden, obwohl sie\nunterschiedliche Aufgaben übernehmen. Das Betriebssystem ist dabei die allgemeine\nGrundlage. Auch die Unterscheidung zwischen Öffnen und Schließen ist wichtig: Beim\nÖffnen wird etwas zur Nutzung bereitgestellt, beim Schließen beendest du die\naktuelle Nutzung. Merke dir die Aufgabe eines Programms, nicht nur seinen Namen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 15,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Textprogramm“ richtig? Kreuze genau\nein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Anwendung zum Schreiben oder Bearbeiten von Text"
      },
      {
       "id": "B",
       "label": "B) das Beenden der aktuellen Nutzung einer Anwendung"
      },
      {
       "id": "C",
       "label": "C) eine Anwendung zum Anzeigen von Bildern"
      }
     ],
     "items": [],
     "answers": [
      "A"
     ],
     "solution": "Richtig: A) eine Anwendung zum Schreiben oder Bearbeiten von Text\n\nBegründung: Das ist die im Text erklärte Bedeutung von Textprogramm."
    },
    {
     "id": 16,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Anwendungen ersetzen immer das gesamte Betriebssystem."
      },
      {
       "id": "B",
       "label": "B) Ein Bildbetrachter ist hauptsächlich zum Schreiben langer Briefe gedacht."
      },
      {
       "id": "C",
       "label": "C) Verschiedene Anwendungen können unterschiedliche Aufgaben erfüllen."
      },
      {
       "id": "D",
       "label": "D) Ein Textprogramm dient zum Bearbeiten von Text."
      }
     ],
     "items": [],
     "answers": [
      "C",
      "D"
     ],
     "solution": "Richtig sind: C) Verschiedene Anwendungen können unterschiedliche Aufgaben erfüllen. / D)\nEin Textprogramm dient zum Bearbeiten von Text.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 17,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Programm bedeutet: eine Software mit Anweisungen für eine bestimmte Aufgabe.",
      "Anwendung bedeutet: eine Anwendung zum Anzeigen von Bildern.",
      "Öffnen bedeutet: das Bereitstellen einer Datei oder Anwendung zur Nutzung.",
      "Bildbetrachter bedeutet: eine Anwendung zum Schreiben oder Bearbeiten von Text."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Programm bedeutet: eine Software mit Anweisungen für eine bestimmte\nAufgabe.\n\n2. Falsch: Anwendung bedeutet: eine Anwendung zum Anzeigen von Bildern.\n\n3. Richtig: Öffnen bedeutet: das Bereitstellen einer Datei oder Anwendung zur Nutzung.\n\n4. Falsch: Bildbetrachter bedeutet: eine Anwendung zum Schreiben oder Bearbeiten von\nText.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 18,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Programm",
       "label": "Programm"
      },
      {
       "id": "Anwendung",
       "label": "Anwendung"
      },
      {
       "id": "Textprogramm",
       "label": "Textprogramm"
      },
      {
       "id": "Bildbetrachter",
       "label": "Bildbetrachter"
      },
      {
       "id": "Öffnen",
       "label": "Öffnen"
      },
      {
       "id": "Schließen",
       "label": "Schließen"
      }
     ],
     "items": [
      "… - Begriff für: eine Anwendung zum Schreiben oder Bearbeiten von Text",
      "… - Begriff für: das Bereitstellen einer Datei oder Anwendung zur Nutzung",
      "… - Begriff für: ein Programm, das Menschen für eine Tätigkeit nutzen",
      "… - Begriff für: das Beenden der aktuellen Nutzung einer Anwendung"
     ],
     "answers": [
      "Textprogramm",
      "Öffnen",
      "Anwendung",
      "Schließen"
     ],
     "solution": "Einzutragen sind: 1. Textprogramm; 2. Öffnen; 3. Anwendung; 4. Schließen.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 19,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) eine Anwendung zum Anzeigen von Bildern"
      },
      {
       "id": "B",
       "label": "B) eine Software mit Anweisungen für eine bestimmte Aufgabe"
      },
      {
       "id": "C",
       "label": "C) das Beenden der aktuellen Nutzung einer Anwendung"
      },
      {
       "id": "D",
       "label": "D) ein Programm, das Menschen für eine Tätigkeit nutzen"
      }
     ],
     "items": [
      "Programm: …",
      "Anwendung: …",
      "Bildbetrachter: …",
      "Schließen: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Programm - eine Software mit Anweisungen für eine bestimmte Aufgabe;\nAnwendung - ein Programm, das Menschen für eine Tätigkeit nutzen; Bildbetrachter - eine\nAnwendung zum Anzeigen von Bildern; Schließen - das Beenden der aktuellen Nutzung einer\nAnwendung.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 20,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Was ist eine Anwendung? (3 Punkte)\n\nb) Wann würdest du ein Textprogramm und wann einen Bildbetrachter nutzen? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Was ist eine Anwendung?\n\nMusterantwort: Eine Anwendung ist ein Programm für eine bestimmte Tätigkeit.\n\nb) Wann würdest du ein Textprogramm und wann einen Bildbetrachter nutzen?\n\nMusterantwort: Zum Schreiben eines Textes ein Textprogramm; zum Anzeigen eines Bildes\neinen Bildbetrachter.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 21,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du willst zuerst einen kurzen Text schreiben und danach ein Foto\nbetrachten.\n\na) Welche Anwendung passt zum ersten Schritt? (4 Punkte)\n\nb) Welche Anwendung passt zum zweiten Schritt, und warum? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du willst zuerst einen kurzen Text schreiben und danach ein Foto betrachten.\n\na) Welche Anwendung passt zum ersten Schritt?\n\nMusterantwort: Ein Textprogramm.\n\nb) Welche Anwendung passt zum zweiten Schritt, und warum?\n\nMusterantwort: Ein Bildbetrachter, weil er Bilder anzeigen kann.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 4,
   "title": "Dateien speichern und Ordner verwenden",
   "text": "Lernabschnitt 4: Dateien speichern und Ordner\nverwenden\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEine Datei ist eine gespeicherte Einheit von Informationen, beispielsweise ein Text\noder Bild. Ordner helfen, Dateien übersichtlich zu sammeln. Durch passende Namen\nkannst du Dateien später leichter wiederfinden. Speichern bedeutet, die aktuelle\nDatei so abzulegen, dass sie erneut geöffnet werden kann. Eine verständliche\nOrdnung ist besonders hilfreich, wenn mit der Zeit viele Dateien entstehen.\n\nGrundbegriffe\nDatei: eine gespeicherte Einheit mit Informationen.\n\nOrdner: ein Ort zum geordneten Sammeln von Dateien.\n\nSpeichern: die aktuelle Datei für die spätere Nutzung ablegen.\n\nDateiname: die Bezeichnung, unter der du eine Datei wiederfindest.\n\nOrdnung: eine übersichtliche Einteilung von Dateien und Ordnern.\n\nWiederfinden: eine abgelegte Datei später gezielt finden.\n\nSo hängen die Begriffe zusammen\nDu erstellst ein neues Textdokument mit Lernnotizen. Zunächst gibst du ihm einen\nverständlichen Namen, etwa Lernnotizen Montag. Anschließend speicherst du es in\neinem passenden Ordner, zum Beispiel Lernen. Beim nächsten Mal öffnest du den\nOrdner und findest die Datei anhand ihres Namens. Sind Dateien ohne erkennbare\nNamen verstreut, wird das Suchen schwieriger. Für den Anfang reicht eine einfache\nRegel: Dateien nach ihrem Inhalt benennen und in sinnvolle Ordner legen. Du musst\nnicht viele Unterordner anlegen, um eine gute Struktur zu haben.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 22,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Dateiname“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine übersichtliche Einteilung von Dateien und Ordnern"
      },
      {
       "id": "B",
       "label": "B) eine gespeicherte Einheit mit Informationen"
      },
      {
       "id": "C",
       "label": "C) die Bezeichnung, unter der du eine Datei wiederfindest"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) die Bezeichnung, unter der du eine Datei wiederfindest\n\nBegründung: Das ist die im Text erklärte Bedeutung von Dateiname."
    },
    {
     "id": 23,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein klarer Dateiname erleichtert das Wiederfinden."
      },
      {
       "id": "B",
       "label": "B) Dateien können niemals in Ordnern liegen."
      },
      {
       "id": "C",
       "label": "C) Ordner können Dateien übersichtlich zusammenhalten."
      },
      {
       "id": "D",
       "label": "D) Speichern bedeutet grundsätzlich, eine Datei für immer zu löschen."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Ein klarer Dateiname erleichtert das Wiederfinden. / C) Ordner können\nDateien übersichtlich zusammenhalten.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 24,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Datei bedeutet: eine gespeicherte Einheit mit Informationen.",
      "Ordner bedeutet: die Bezeichnung, unter der du eine Datei wiederfindest.",
      "Ordnung bedeutet: eine übersichtliche Einteilung von Dateien und Ordnern.",
      "Dateiname bedeutet: die aktuelle Datei für die spätere Nutzung ablegen."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Datei bedeutet: eine gespeicherte Einheit mit Informationen.\n\n2. Falsch: Ordner bedeutet: die Bezeichnung, unter der du eine Datei wiederfindest.\n\n3. Richtig: Ordnung bedeutet: eine übersichtliche Einteilung von Dateien und Ordnern.\n\n4. Falsch: Dateiname bedeutet: die aktuelle Datei für die spätere Nutzung ablegen.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 25,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Datei",
       "label": "Datei"
      },
      {
       "id": "Ordner",
       "label": "Ordner"
      },
      {
       "id": "Speichern",
       "label": "Speichern"
      },
      {
       "id": "Dateiname",
       "label": "Dateiname"
      },
      {
       "id": "Ordnung",
       "label": "Ordnung"
      },
      {
       "id": "Wiederfinden",
       "label": "Wiederfinden"
      }
     ],
     "items": [
      "… - Begriff für: die aktuelle Datei für die spätere Nutzung ablegen",
      "… - Begriff für: eine übersichtliche Einteilung von Dateien und Ordnern",
      "… - Begriff für: ein Ort zum geordneten Sammeln von Dateien",
      "… - Begriff für: eine abgelegte Datei später gezielt finden"
     ],
     "answers": [
      "Speichern",
      "Ordnung",
      "Ordner",
      "Wiederfinden"
     ],
     "solution": "Einzutragen sind: 1. Speichern; 2. Ordnung; 3. Ordner; 4. Wiederfinden.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 26,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) die Bezeichnung, unter der du eine Datei wiederfindest"
      },
      {
       "id": "B",
       "label": "B) eine gespeicherte Einheit mit Informationen"
      },
      {
       "id": "C",
       "label": "C) eine abgelegte Datei später gezielt finden"
      },
      {
       "id": "D",
       "label": "D) ein Ort zum geordneten Sammeln von Dateien"
      }
     ],
     "items": [
      "Datei: …",
      "Ordner: …",
      "Dateiname: …",
      "Wiederfinden: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Datei - eine gespeicherte Einheit mit Informationen; Ordner - ein Ort zum\ngeordneten Sammeln von Dateien; Dateiname - die Bezeichnung, unter der du eine Datei\nwiederfindest; Wiederfinden - eine abgelegte Datei später gezielt finden.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 27,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Was ist eine Datei, was ist ein Ordner? (3 Punkte)\n\nb) Wie erleichterst du dir das Wiederfinden eigener Dateien? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Was ist eine Datei, was ist ein Ordner?\n\nMusterantwort: Eine Datei enthält gespeicherte Informationen; ein Ordner dient dem\nübersichtlichen Sammeln von Dateien.\n\nb) Wie erleichterst du dir das Wiederfinden eigener Dateien?\n\nMusterantwort: Durch verständliche Dateinamen und passende Ordner.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 28,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du möchtest drei Arbeitsblätter und einen persönlichen Text ordentlich\nablegen.\n\na) Wie könntest du die Arbeitsblätter sammeln? (4 Punkte)\n\nb) Wie sollte der persönliche Text benannt oder abgelegt sein? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du möchtest drei Arbeitsblätter und einen persönlichen Text ordentlich ablegen.\n\na) Wie könntest du die Arbeitsblätter sammeln?\n\nMusterantwort: In einem Ordner namens Arbeitsblätter mit klaren einzelnen Dateinamen.\n\nb) Wie sollte der persönliche Text benannt oder abgelegt sein?\n\nMusterantwort: Mit einem verständlichen Namen in einem passenden Ordner, sodass er sich\nleicht finden lässt.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 5,
   "title": "Dateiendungen und Benutzerkonten",
   "text": "Lernabschnitt 5: Dateiendungen und\nBenutzerkonten\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nDateien haben oft eine Endung nach einem Punkt im Namen. Die Endung gibt einen\nHinweis auf die Art der Datei. Zum Beispiel steht .txt häufig für eine einfache\nTextdatei, .pdf für ein Dokument zum Anzeigen oder Drucken und .jpg für eine\nBilddatei. Ein Benutzerkonto gehört zu einer Person, die einen Computer verwendet.\nSo können verschiedene Personen mit ihrem jeweils eigenen Konto arbeiten.\n\nGrundbegriffe\nDateiendung: der Teil des Dateinamens nach dem letzten Punkt.\n\n.txt: eine häufige Endung einfacher Textdateien.\n\n.pdf: eine häufige Endung von Dokumenten zum Lesen oder Drucken.\n\n.jpg: eine häufige Endung von Bilddateien.\n\nBenutzerkonto: eine persönliche Anmeldung und Umgebung zur Computernutzung.\n\nAnmeldung: das Einloggen in das passende Benutzerkonto.\n\nSo hängen die Begriffe zusammen\nWenn du die Datei Bericht.pdf siehst, hilft dir die Endung beim Einordnen. Ein Foto mit\ndem Namen Urlaub.jpg ist dagegen als Bilddatei erkennbar. Eine Dateiendung ist ein\nHinweis und nicht der ganze Inhalt der Datei. Benutzerkonten erfüllen eine andere\nAufgabe: Sie unterscheiden, wer den Computer gerade nutzt. Beim Anmelden wählst\ndu dein Benutzerkonto aus. Wenn mehrere Menschen einen Computer verwenden,\nkann das die persönliche Nutzung übersichtlicher machen. Dateiendungen betreffen\nalso Dateien; Benutzerkonten betreffen Personen, die den Computer bedienen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 29,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Benutzerkonto“ richtig? Kreuze genau\nein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine häufige Endung einfacher Textdateien"
      },
      {
       "id": "B",
       "label": "B) eine persönliche Anmeldung und Umgebung zur Computernutzung"
      },
      {
       "id": "C",
       "label": "C) das Einloggen in das passende Benutzerkonto"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) eine persönliche Anmeldung und Umgebung zur Computernutzung\n\nBegründung: Das ist die im Text erklärte Bedeutung von Benutzerkonto."
    },
    {
     "id": 30,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Die Endung .jpg wird häufig für Bilder verwendet."
      },
      {
       "id": "B",
       "label": "B) Die Endung .pdf bezeichnet grundsätzlich eine Computermaus."
      },
      {
       "id": "C",
       "label": "C) Ein Benutzerkonto gehört zur Nutzung durch eine Person."
      },
      {
       "id": "D",
       "label": "D) Eine Dateiendung steht immer vor dem gesamten Dateinamen."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Die Endung .jpg wird häufig für Bilder verwendet. / C) Ein Benutzerkonto\ngehört zur Nutzung durch eine Person.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 31,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Dateiendung bedeutet: der Teil des Dateinamens nach dem letzten Punkt.",
      ".txt bedeutet: eine häufige Endung von Bilddateien.",
      "Benutzerkonto bedeutet: eine persönliche Anmeldung und Umgebung zur Computernutzung.",
      ".jpg bedeutet: eine häufige Endung von Dokumenten zum Lesen oder Drucken."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Dateiendung bedeutet: der Teil des Dateinamens nach dem letzten Punkt.\n\n2. Falsch: .txt bedeutet: eine häufige Endung von Bilddateien.\n\n3. Richtig: Benutzerkonto bedeutet: eine persönliche Anmeldung und Umgebung zur\nComputernutzung.\n\n4. Falsch: .jpg bedeutet: eine häufige Endung von Dokumenten zum Lesen oder Drucken.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 32,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Dateiendung",
       "label": "Dateiendung"
      },
      {
       "id": ".txt",
       "label": ".txt"
      },
      {
       "id": ".pdf",
       "label": ".pdf"
      },
      {
       "id": ".jpg",
       "label": ".jpg"
      },
      {
       "id": "Benutzerkonto",
       "label": "Benutzerkonto"
      },
      {
       "id": "Anmeldung",
       "label": "Anmeldung"
      }
     ],
     "items": [
      "… - Begriff für: eine häufige Endung von Dokumenten zum Lesen oder Drucken",
      "… - Begriff für: eine persönliche Anmeldung und Umgebung zur Computernutzung",
      "… - Begriff für: eine häufige Endung einfacher Textdateien",
      "… - Begriff für: das Einloggen in das passende Benutzerkonto"
     ],
     "answers": [
      ".pdf",
      "Benutzerkonto",
      ".txt",
      "Anmeldung"
     ],
     "solution": "Einzutragen sind: 1. .pdf; 2. Benutzerkonto; 3. .txt; 4. Anmeldung.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 33,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) eine häufige Endung von Bilddateien"
      },
      {
       "id": "B",
       "label": "B) der Teil des Dateinamens nach dem letzten Punkt"
      },
      {
       "id": "C",
       "label": "C) das Einloggen in das passende Benutzerkonto"
      },
      {
       "id": "D",
       "label": "D) eine häufige Endung einfacher Textdateien"
      }
     ],
     "items": [
      "Dateiendung: …",
      ".txt: …",
      ".jpg: …",
      "Anmeldung: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Dateiendung - der Teil des Dateinamens nach dem letzten Punkt; .txt - eine\nhäufige Endung einfacher Textdateien; .jpg - eine häufige Endung von Bilddateien; Anmeldung - das\nEinloggen in das passende Benutzerkonto.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 34,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Was sagt die Endung einer Datei aus? (3 Punkte)\n\nb) Wozu dient ein Benutzerkonto? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Was sagt die Endung einer Datei aus?\n\nMusterantwort: Sie gibt einen Hinweis auf die Dateiart, zum Beispiel Text, Bild oder\nDokument.\n\nb) Wozu dient ein Benutzerkonto?\n\nMusterantwort: Es ermöglicht einer Person eine eigene Anmeldung beziehungsweise\nNutzungsumgebung.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 35,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Du findest auf einem gemeinsam verwendeten Computer die Dateien\nInfo.txt und Bild.jpg.\n\na) Welche Datei ist wahrscheinlich ein einfacher Text, welche ein Bild? (4 Punkte)\n\nb) Wie unterscheidet sich das von einem Benutzerkonto? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Du findest auf einem gemeinsam verwendeten Computer die Dateien Info.txt\nund Bild.jpg.\n\na) Welche Datei ist wahrscheinlich ein einfacher Text, welche ein Bild?\n\nMusterantwort: Info.txt ist wahrscheinlich ein einfacher Text; Bild.jpg wahrscheinlich ein\nBild.\n\nb) Wie unterscheidet sich das von einem Benutzerkonto?\n\nMusterantwort: Dateiendungen zeigen Dateiarten an; ein Benutzerkonto steht für die\nAnmeldung einer Person.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  }
 ]
}
"""########,
########"""
{
 "id": 4,
 "title": "Netzwerke und Internet",
 "sections": [
  {
   "id": 1,
   "title": "Netzwerke und Internet unterscheiden",
   "text": "Lernabschnitt 1: Netzwerke und Internet\nunterscheiden\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Computernetzwerk entsteht, wenn mehrere Geräte so verbunden sind, dass sie\nInformationen austauschen können. Ein lokales Netzwerk verbindet Geräte in einem\nbegrenzten Bereich, etwa innerhalb einer Wohnung. Das Internet verbindet viele\nNetzwerke weltweit. Die Begriffe Netzwerk und Internet sind deshalb nicht\ngleichbedeutend. Ein lokales Netzwerk kann grundsätzlich auch ohne Verbindung zum\nInternet bestehen.\n\nGrundbegriffe\nNetzwerk: eine Verbindung von Geräten zum Austausch von Daten.\n\nlokales Netzwerk: ein Netzwerk in einem begrenzten Bereich.\n\nInternet: ein weltweiter Verbund vieler Netzwerke.\n\nGerät: zum Beispiel ein Computer oder Drucker im Netzwerk.\n\nDatenaustausch: das Übertragen von Informationen zwischen Geräten.\n\nVerbindung: eine Möglichkeit, Informationen zwischen Geräten zu senden.\n\nSo hängen die Begriffe zusammen\nStell dir einen Computer und einen Drucker in derselben Wohnung vor. Sind beide\nüber das Heimnetzwerk verbunden, können sie Daten miteinander austauschen.\nDafür muss nicht jede einzelne Kommunikation über das Internet laufen. Wenn du\ndagegen Informationen aus einem Angebot außerhalb des eigenen Netzes abrufst,\nwird eine Verbindung ins Internet benötigt. Achte bei Beispielen darauf, welches Ziel\nerreicht werden soll: Geht es um Geräte in deiner Wohnung oder um ein entferntes\nAngebot? Diese Frage hilft, lokales Netzwerk und Internet voneinander abzugrenzen.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 1,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Netzwerk“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Netzwerk in einem begrenzten Bereich"
      },
      {
       "id": "B",
       "label": "B) eine Verbindung von Geräten zum Austausch von Daten"
      },
      {
       "id": "C",
       "label": "C) zum Beispiel ein Computer oder Drucker im Netzwerk"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) eine Verbindung von Geräten zum Austausch von Daten\n\nBegründung: Das ist die im Text erklärte Bedeutung von Netzwerk."
    },
    {
     "id": 2,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Jedes Netzwerk ist automatisch das gesamte Internet."
      },
      {
       "id": "B",
       "label": "B) Ein lokales Netzwerk verbindet Geräte in einem begrenzten Bereich."
      },
      {
       "id": "C",
       "label": "C) In einem lokalen Netzwerk können grundsätzlich keine Daten ausgetauscht werden."
      },
      {
       "id": "D",
       "label": "D) Das Internet verbindet viele Netzwerke weltweit."
      }
     ],
     "items": [],
     "answers": [
      "B",
      "D"
     ],
     "solution": "Richtig sind: B) Ein lokales Netzwerk verbindet Geräte in einem begrenzten Bereich. / D) Das\nInternet verbindet viele Netzwerke weltweit.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 3,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Netzwerk bedeutet: eine Verbindung von Geräten zum Austausch von Daten.",
      "lokales Netzwerk bedeutet: zum Beispiel ein Computer oder Drucker im Netzwerk.",
      "Datenaustausch bedeutet: das Übertragen von Informationen zwischen Geräten.",
      "Gerät bedeutet: ein weltweiter Verbund vieler Netzwerke."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Netzwerk bedeutet: eine Verbindung von Geräten zum Austausch von Daten.\n\n2. Falsch: lokales Netzwerk bedeutet: zum Beispiel ein Computer oder Drucker im Netzwerk.\n\n3. Richtig: Datenaustausch bedeutet: das Übertragen von Informationen zwischen Geräten.\n\n4. Falsch: Gerät bedeutet: ein weltweiter Verbund vieler Netzwerke.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 4,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Netzwerk",
       "label": "Netzwerk"
      },
      {
       "id": "lokales Netzwerk",
       "label": "lokales Netzwerk"
      },
      {
       "id": "Internet",
       "label": "Internet"
      },
      {
       "id": "Gerät",
       "label": "Gerät"
      },
      {
       "id": "Datenaustausch",
       "label": "Datenaustausch"
      },
      {
       "id": "Verbindung",
       "label": "Verbindung"
      }
     ],
     "items": [
      "… - Begriff für: ein weltweiter Verbund vieler Netzwerke",
      "… - Begriff für: das Übertragen von Informationen zwischen Geräten",
      "… - Begriff für: ein Netzwerk in einem begrenzten Bereich",
      "… - Begriff für: eine Möglichkeit, Informationen zwischen Geräten zu senden"
     ],
     "answers": [
      "Internet",
      "Datenaustausch",
      "lokales Netzwerk",
      "Verbindung"
     ],
     "solution": "Einzutragen sind: 1. Internet; 2. Datenaustausch; 3. lokales Netzwerk; 4. Verbindung.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 5,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) zum Beispiel ein Computer oder Drucker im Netzwerk"
      },
      {
       "id": "B",
       "label": "B) eine Verbindung von Geräten zum Austausch von Daten"
      },
      {
       "id": "C",
       "label": "C) eine Möglichkeit, Informationen zwischen Geräten zu senden"
      },
      {
       "id": "D",
       "label": "D) ein Netzwerk in einem begrenzten Bereich"
      }
     ],
     "items": [
      "Netzwerk: …",
      "lokales Netzwerk: …",
      "Gerät: …",
      "Verbindung: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Netzwerk - eine Verbindung von Geräten zum Austausch von Daten; lokales\nNetzwerk - ein Netzwerk in einem begrenzten Bereich; Gerät - zum Beispiel ein Computer oder\nDrucker im Netzwerk; Verbindung - eine Möglichkeit, Informationen zwischen Geräten zu senden.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 6,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Was ist ein Computernetzwerk? (3 Punkte)\n\nb) Was unterscheidet ein lokales Netzwerk vom Internet? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Was ist ein Computernetzwerk?\n\nMusterantwort: Eine Verbindung mehrerer Geräte, damit Informationen ausgetauscht\nwerden können.\n\nb) Was unterscheidet ein lokales Netzwerk vom Internet?\n\nMusterantwort: Ein lokales Netzwerk umfasst einen begrenzten Bereich; das Internet\nverbindet weltweit viele Netzwerke.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 7,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Ein PC und ein Drucker stehen in derselben Wohnung und sind\nmiteinander verbunden.\n\na) Ist das ein Beispiel für ein lokales Netzwerk? Begründe. (4 Punkte)\n\nb) Wann wäre zusätzlich eine Internetverbindung nötig? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Ein PC und ein Drucker stehen in derselben Wohnung und sind miteinander\nverbunden.\n\na) Ist das ein Beispiel für ein lokales Netzwerk? Begründe.\n\nMusterantwort: Ja. Die Geräte sind in einem begrenzten Bereich miteinander verbunden.\n\nb) Wann wäre zusätzlich eine Internetverbindung nötig?\n\nMusterantwort: Wenn Daten zu einem Angebot außerhalb des lokalen Netzwerks übertragen\noder von dort abgerufen werden sollen.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 2,
   "title": "LAN, WLAN und Netzwerkkabel",
   "text": "Lernabschnitt 2: LAN, WLAN und Netzwerkkabel\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nGeräte können auf verschiedene Weise mit einem lokalen Netzwerk verbunden\nwerden. LAN bezeichnet das lokale Netzwerk; im Alltag meint man mit einer\nLAN-Verbindung häufig eine Verbindung über Netzwerkkabel. WLAN bedeutet\ndrahtloses lokales Netzwerk. Bei WLAN werden die Daten ohne Netzwerkkabel\nzwischen den beteiligten Geräten übertragen. Beide Wege können Geräte in\ndemselben Heimnetzwerk verbinden.\n\nGrundbegriffe\nLAN: ein lokales Netzwerk, häufig über Kabel genutzt.\n\nWLAN: ein drahtloses lokales Netzwerk.\n\nNetzwerkkabel: ein Kabel, das Netzwerkgeräte direkt verbinden kann.\n\ndrahtlos: ohne Netzwerkkabel zwischen den Geräten.\n\nKabelverbindung: eine direkte Verbindung über ein geeignetes Kabel.\n\nHeimnetzwerk: ein lokales Netzwerk innerhalb einer Wohnung oder eines Hauses.\n\nSo hängen die Begriffe zusammen\nEin Schreibtischcomputer kann mit einem Netzwerkkabel verbunden sein. Ein\ntragbarer Computer kann stattdessen WLAN nutzen. Beide können dann grundsätzlich\nmit Geräten im selben lokalen Netz kommunizieren. Eine Kabelverbindung benötigt\neinen passenden Anschluss und ein Kabel. Eine WLAN-Verbindung benötigt dagegen\neine geeignete drahtlose Verbindung. Für die Grundlagen musst du dir keine\ntechnischen Einzelheiten der Funkübertragung merken. Entscheidend ist: Kabel oder\ndrahtlos beschreibt den Weg der Verbindung, lokal oder Internet beschreibt dagegen,\nwelcher Netzwerkbereich gemeint ist.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 8,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „WLAN“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) eine direkte Verbindung über ein geeignetes Kabel"
      },
      {
       "id": "B",
       "label": "B) ein Kabel, das Netzwerkgeräte direkt verbinden kann"
      },
      {
       "id": "C",
       "label": "C) ein drahtloses lokales Netzwerk"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) ein drahtloses lokales Netzwerk\n\nBegründung: Das ist die im Text erklärte Bedeutung von WLAN."
    },
    {
     "id": 9,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) WLAN verbindet Geräte ohne Netzwerkkabel."
      },
      {
       "id": "B",
       "label": "B) Ein Netzwerkkabel kann Geräte mit einem Netzwerk verbinden."
      },
      {
       "id": "C",
       "label": "C) WLAN ist eine andere Bezeichnung für eine gedruckte Datei."
      },
      {
       "id": "D",
       "label": "D) Eine Kabelverbindung ist grundsätzlich ohne jedes Kabel möglich."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "B"
     ],
     "solution": "Richtig sind: A) WLAN verbindet Geräte ohne Netzwerkkabel. / B) Ein Netzwerkkabel kann\nGeräte mit einem Netzwerk verbinden.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 10,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "LAN bedeutet: ein lokales Netzwerk, häufig über Kabel genutzt.",
      "WLAN bedeutet: ohne Netzwerkkabel zwischen den Geräten.",
      "Kabelverbindung bedeutet: eine direkte Verbindung über ein geeignetes Kabel.",
      "drahtlos bedeutet: ein Kabel, das Netzwerkgeräte direkt verbinden kann."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: LAN bedeutet: ein lokales Netzwerk, häufig über Kabel genutzt.\n\n2. Falsch: WLAN bedeutet: ohne Netzwerkkabel zwischen den Geräten.\n\n3. Richtig: Kabelverbindung bedeutet: eine direkte Verbindung über ein geeignetes Kabel.\n\n4. Falsch: drahtlos bedeutet: ein Kabel, das Netzwerkgeräte direkt verbinden kann.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 11,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "LAN",
       "label": "LAN"
      },
      {
       "id": "WLAN",
       "label": "WLAN"
      },
      {
       "id": "Netzwerkkabel",
       "label": "Netzwerkkabel"
      },
      {
       "id": "drahtlos",
       "label": "drahtlos"
      },
      {
       "id": "Kabelverbindung",
       "label": "Kabelverbindung"
      },
      {
       "id": "Heimnetzwerk",
       "label": "Heimnetzwerk"
      }
     ],
     "items": [
      "… - Begriff für: ein Kabel, das Netzwerkgeräte direkt verbinden kann",
      "… - Begriff für: eine direkte Verbindung über ein geeignetes Kabel",
      "… - Begriff für: ein drahtloses lokales Netzwerk",
      "… - Begriff für: ein lokales Netzwerk innerhalb einer Wohnung oder eines Hauses"
     ],
     "answers": [
      "Netzwerkkabel",
      "Kabelverbindung",
      "WLAN",
      "Heimnetzwerk"
     ],
     "solution": "Einzutragen sind: 1. Netzwerkkabel; 2. Kabelverbindung; 3. WLAN; 4. Heimnetzwerk.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 12,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) ohne Netzwerkkabel zwischen den Geräten"
      },
      {
       "id": "B",
       "label": "B) ein lokales Netzwerk, häufig über Kabel genutzt"
      },
      {
       "id": "C",
       "label": "C) ein lokales Netzwerk innerhalb einer Wohnung oder eines Hauses"
      },
      {
       "id": "D",
       "label": "D) ein drahtloses lokales Netzwerk"
      }
     ],
     "items": [
      "LAN: …",
      "WLAN: …",
      "drahtlos: …",
      "Heimnetzwerk: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: LAN - ein lokales Netzwerk, häufig über Kabel genutzt; WLAN - ein drahtloses\nlokales Netzwerk; drahtlos - ohne Netzwerkkabel zwischen den Geräten; Heimnetzwerk - ein lokales\nNetzwerk innerhalb einer Wohnung oder eines Hauses.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 13,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Erkläre den Unterschied zwischen LAN mit Kabel und WLAN. (3 Punkte)\n\nb) Nenne eine Situation für eine Kabel- und eine für eine WLAN-Verbindung. (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Erkläre den Unterschied zwischen LAN mit Kabel und WLAN.\n\nMusterantwort: Bei einer kabelgebundenen LAN-Verbindung ist ein Netzwerkkabel\nvorhanden; WLAN nutzt eine drahtlose Verbindung.\n\nb) Nenne eine Situation für eine Kabel- und eine für eine WLAN-Verbindung.\n\nMusterantwort: Zum Beispiel ein Schreibtisch-PC per Netzwerkkabel und ein tragbarer\nComputer per WLAN.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 14,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Im Wohnzimmer soll ein feststehender PC per Kabel und ein Laptop ohne\nKabel verbunden werden.\n\na) Welche Verbindung nutzt der feststehende PC? (4 Punkte)\n\nb) Welche Verbindung nutzt der Laptop? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Im Wohnzimmer soll ein feststehender PC per Kabel und ein Laptop ohne Kabel\nverbunden werden.\n\na) Welche Verbindung nutzt der feststehende PC?\n\nMusterantwort: Eine kabelgebundene LAN-Verbindung mit Netzwerkkabel.\n\nb) Welche Verbindung nutzt der Laptop?\n\nMusterantwort: WLAN, also ein drahtloses lokales Netzwerk.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 3,
   "title": "Router und Switch",
   "text": "Lernabschnitt 3: Router und Switch\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nIn Netzwerken übernehmen verschiedene Geräte bestimmte Aufgaben. Ein Router\nverbindet Netzwerke miteinander und kann den Zugang vom Heimnetzwerk zum\nInternet ermöglichen. Ein Switch verbindet mehrere Geräte innerhalb eines lokalen,\nkabelgebundenen Netzwerks. Router und Switch erfüllen deshalb verschiedene\nAufgaben, auch wenn beide mit Netzwerkverbindungen zu tun haben.\n\nGrundbegriffe\nRouter: ein Gerät zum Verbinden unterschiedlicher Netzwerke.\n\nSwitch: ein Gerät zum Verbinden mehrerer Geräte im lokalen Netzwerk.\n\nHeimnetz: das lokale Netzwerk zuhause.\n\nInternetzugang: die Verbindung des Heimnetzes mit dem Internet.\n\nNetzwerkgerät: ein Gerät mit einer Aufgabe innerhalb des Netzwerks.\n\nVerkabelung: das Verbinden von Netzwerkgeräten mit Kabeln.\n\nSo hängen die Begriffe zusammen\nEin Heimrouter kann die Verbindung des eigenen Netzes zum Internet herstellen.\nWenn im Arbeitszimmer mehrere Geräte über Netzwerkkabel miteinander verbunden\nwerden sollen, kann ein Switch zusätzliche Verbindungen zwischen diesen Geräten\nermöglichen. Ein Switch ist jedoch nicht einfach gleichbedeutend mit dem Internet.\nFür ein einfaches Heimnetzwerk solltest du dir merken, dass Router den Übergang\nzwischen Netzen herstellen und Switches Geräte innerhalb eines lokalen Netzes\nverbinden. Oft arbeiten verschiedene Netzwerkgeräte zusammen, damit alle\nverbundenen Computer sinnvoll kommunizieren können.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 15,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Heimnetz“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) das lokale Netzwerk zuhause"
      },
      {
       "id": "B",
       "label": "B) das Verbinden von Netzwerkgeräten mit Kabeln"
      },
      {
       "id": "C",
       "label": "C) die Verbindung des Heimnetzes mit dem Internet"
      }
     ],
     "items": [],
     "answers": [
      "A"
     ],
     "solution": "Richtig: A) das lokale Netzwerk zuhause\n\nBegründung: Das ist die im Text erklärte Bedeutung von Heimnetz."
    },
    {
     "id": 16,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein Router kann niemals zwei Netzwerke verbinden."
      },
      {
       "id": "B",
       "label": "B) Ein Switch ist grundsätzlich das gleiche wie eine Bilddatei."
      },
      {
       "id": "C",
       "label": "C) Ein Switch verbindet Geräte innerhalb eines lokalen Netzwerks."
      },
      {
       "id": "D",
       "label": "D) Ein Router kann das Heimnetz mit dem Internet verbinden."
      }
     ],
     "items": [],
     "answers": [
      "C",
      "D"
     ],
     "solution": "Richtig sind: C) Ein Switch verbindet Geräte innerhalb eines lokalen Netzwerks. / D) Ein\nRouter kann das Heimnetz mit dem Internet verbinden.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 17,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Router bedeutet: ein Gerät zum Verbinden unterschiedlicher Netzwerke.",
      "Switch bedeutet: die Verbindung des Heimnetzes mit dem Internet.",
      "Netzwerkgerät bedeutet: ein Gerät mit einer Aufgabe innerhalb des Netzwerks.",
      "Internetzugang bedeutet: das lokale Netzwerk zuhause."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Router bedeutet: ein Gerät zum Verbinden unterschiedlicher Netzwerke.\n\n2. Falsch: Switch bedeutet: die Verbindung des Heimnetzes mit dem Internet.\n\n3. Richtig: Netzwerkgerät bedeutet: ein Gerät mit einer Aufgabe innerhalb des Netzwerks.\n\n4. Falsch: Internetzugang bedeutet: das lokale Netzwerk zuhause.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 18,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Router",
       "label": "Router"
      },
      {
       "id": "Switch",
       "label": "Switch"
      },
      {
       "id": "Heimnetz",
       "label": "Heimnetz"
      },
      {
       "id": "Internetzugang",
       "label": "Internetzugang"
      },
      {
       "id": "Netzwerkgerät",
       "label": "Netzwerkgerät"
      },
      {
       "id": "Verkabelung",
       "label": "Verkabelung"
      }
     ],
     "items": [
      "… - Begriff für: das lokale Netzwerk zuhause",
      "… - Begriff für: ein Gerät mit einer Aufgabe innerhalb des Netzwerks",
      "… - Begriff für: ein Gerät zum Verbinden mehrerer Geräte im lokalen Netzwerk",
      "… - Begriff für: das Verbinden von Netzwerkgeräten mit Kabeln"
     ],
     "answers": [
      "Heimnetz",
      "Netzwerkgerät",
      "Switch",
      "Verkabelung"
     ],
     "solution": "Einzutragen sind: 1. Heimnetz; 2. Netzwerkgerät; 3. Switch; 4. Verkabelung.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 19,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) die Verbindung des Heimnetzes mit dem Internet"
      },
      {
       "id": "B",
       "label": "B) ein Gerät zum Verbinden unterschiedlicher Netzwerke"
      },
      {
       "id": "C",
       "label": "C) das Verbinden von Netzwerkgeräten mit Kabeln"
      },
      {
       "id": "D",
       "label": "D) ein Gerät zum Verbinden mehrerer Geräte im lokalen Netzwerk"
      }
     ],
     "items": [
      "Router: …",
      "Switch: …",
      "Internetzugang: …",
      "Verkabelung: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Router - ein Gerät zum Verbinden unterschiedlicher Netzwerke; Switch - ein Gerät\nzum Verbinden mehrerer Geräte im lokalen Netzwerk; Internetzugang - die Verbindung des\nHeimnetzes mit dem Internet; Verkabelung - das Verbinden von Netzwerkgeräten mit Kabeln.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 20,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Welche Aufgabe hat ein Router? (3 Punkte)\n\nb) Wofür wird ein Switch verwendet? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Welche Aufgabe hat ein Router?\n\nMusterantwort: Ein Router verbindet Netzwerke und kann das Heimnetz mit dem Internet\nverbinden.\n\nb) Wofür wird ein Switch verwendet?\n\nMusterantwort: Mit einem Switch lassen sich mehrere Geräte in einem lokalen Netzwerk\nverbinden.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 21,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Mehrere PCs sollen im gleichen Heimnetz miteinander verbunden sein.\nAußerdem wird Internetzugang benötigt.\n\na) Welches Gerät ist besonders für die Verbindung mehrerer lokaler Geräte zuständig? (4\nPunkte)\n\nb) Welches Gerät stellt den Übergang zum Internet her? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Mehrere PCs sollen im gleichen Heimnetz miteinander verbunden sein.\nAußerdem wird Internetzugang benötigt.\n\na) Welches Gerät ist besonders für die Verbindung mehrerer lokaler Geräte zuständig?\n\nMusterantwort: Ein Switch kann mehrere Geräte innerhalb des lokalen Netzwerks verbinden.\n\nb) Welches Gerät stellt den Übergang zum Internet her?\n\nMusterantwort: Ein Router verbindet das Heimnetz mit anderen Netzwerken\nbeziehungsweise dem Internet.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 4,
   "title": "IP-Adressen und Kommunikation",
   "text": "Lernabschnitt 4: IP-Adressen und Kommunikation\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nDamit Geräte in einem Netzwerk Daten an das richtige Ziel schicken können,\nbenötigen sie erkennbare Adressen. Eine IP-Adresse ist eine solche Netzwerkadresse.\nSie hilft dabei, ein Gerät beziehungsweise einen Netzwerkanschluss bei der\nÜbertragung zu erreichen. Wenn ein Gerät Daten sendet, werden diese an ein\nbestimmtes Ziel weitergeleitet. Die IP-Adresse ist deshalb vergleichbar mit einer\nZielangabe im Netzwerk.\n\nGrundbegriffe\nIP-Adresse: eine Adresse für die Zuordnung eines Ziels im Netzwerk.\n\nAbsender: das Gerät, das Daten verschickt.\n\nEmpfänger: das Gerät, das Daten erhalten soll.\n\nDatenpaket: ein Teil der Daten, der im Netzwerk übertragen wird.\n\nÜbertragung: das Senden von Daten zwischen Geräten.\n\nZieladresse: die Angabe, an welches Ziel Daten gelangen sollen.\n\nSo hängen die Begriffe zusammen\nStell dir vor, ein Computer soll eine Information an einen anderen Computer schicken.\nDas sendende Gerät ist der Absender, das andere der Empfänger. Für die\nÜbertragung ist es hilfreich, das Ziel im Netzwerk eindeutig zu bestimmen. Genau\ndafür werden IP-Adressen verwendet. Die zu übertragenden Informationen werden in\nder Netzwerkkommunikation in Teile aufgeteilt, die Datenpakete genannt werden. Für\ndiese Einstiegsaufgaben musst du keine IP-Adressen berechnen. Du sollst nur erklären\nkönnen, warum Netzwerkadressen und die Unterscheidung zwischen Absender und\nEmpfänger sinnvoll sind.\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 22,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Datenpaket“ richtig? Kreuze genau\nein Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) das Senden von Daten zwischen Geräten"
      },
      {
       "id": "B",
       "label": "B) eine Adresse für die Zuordnung eines Ziels im Netzwerk"
      },
      {
       "id": "C",
       "label": "C) ein Teil der Daten, der im Netzwerk übertragen wird"
      }
     ],
     "items": [],
     "answers": [
      "C"
     ],
     "solution": "Richtig: C) ein Teil der Daten, der im Netzwerk übertragen wird\n\nBegründung: Das ist die im Text erklärte Bedeutung von Datenpaket."
    },
    {
     "id": 23,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Bei einer Übertragung gibt es einen Absender und einen Empfänger."
      },
      {
       "id": "B",
       "label": "B) Beim Datenaustausch muss grundsätzlich niemand wissen, welches Ziel gemeint ist."
      },
      {
       "id": "C",
       "label": "C) IP-Adressen helfen, Ziele in einem Netzwerk zuzuordnen."
      },
      {
       "id": "D",
       "label": "D) Eine IP-Adresse ist ausschließlich die Farbe des Netzwerkkabels."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Bei einer Übertragung gibt es einen Absender und einen Empfänger. / C)\nIP-Adressen helfen, Ziele in einem Netzwerk zuzuordnen.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 24,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "IP-Adresse bedeutet: eine Adresse für die Zuordnung eines Ziels im Netzwerk.",
      "Absender bedeutet: ein Teil der Daten, der im Netzwerk übertragen wird.",
      "Übertragung bedeutet: das Senden von Daten zwischen Geräten.",
      "Datenpaket bedeutet: das Gerät, das Daten erhalten soll."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: IP-Adresse bedeutet: eine Adresse für die Zuordnung eines Ziels im Netzwerk.\n\n2. Falsch: Absender bedeutet: ein Teil der Daten, der im Netzwerk übertragen wird.\n\n3. Richtig: Übertragung bedeutet: das Senden von Daten zwischen Geräten.\n\n4. Falsch: Datenpaket bedeutet: das Gerät, das Daten erhalten soll.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 25,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "IP-Adresse",
       "label": "IP-Adresse"
      },
      {
       "id": "Absender",
       "label": "Absender"
      },
      {
       "id": "Empfänger",
       "label": "Empfänger"
      },
      {
       "id": "Datenpaket",
       "label": "Datenpaket"
      },
      {
       "id": "Übertragung",
       "label": "Übertragung"
      },
      {
       "id": "Zieladresse",
       "label": "Zieladresse"
      }
     ],
     "items": [
      "… - Begriff für: das Gerät, das Daten erhalten soll",
      "… - Begriff für: das Senden von Daten zwischen Geräten",
      "… - Begriff für: das Gerät, das Daten verschickt",
      "… - Begriff für: die Angabe, an welches Ziel Daten gelangen sollen"
     ],
     "answers": [
      "Empfänger",
      "Übertragung",
      "Absender",
      "Zieladresse"
     ],
     "solution": "Einzutragen sind: 1. Empfänger; 2. Übertragung; 3. Absender; 4. Zieladresse.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 26,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Teil der Daten, der im Netzwerk übertragen wird"
      },
      {
       "id": "B",
       "label": "B) eine Adresse für die Zuordnung eines Ziels im Netzwerk"
      },
      {
       "id": "C",
       "label": "C) die Angabe, an welches Ziel Daten gelangen sollen"
      },
      {
       "id": "D",
       "label": "D) das Gerät, das Daten verschickt"
      }
     ],
     "items": [
      "IP-Adresse: …",
      "Absender: …",
      "Datenpaket: …",
      "Zieladresse: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: IP-Adresse - eine Adresse für die Zuordnung eines Ziels im Netzwerk; Absender -\ndas Gerät, das Daten verschickt; Datenpaket - ein Teil der Daten, der im Netzwerk übertragen wird;\nZieladresse - die Angabe, an welches Ziel Daten gelangen sollen.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 27,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Warum gibt es IP-Adressen? (3 Punkte)\n\nb) Was ist der Unterschied zwischen Absender und Empfänger? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Warum gibt es IP-Adressen?\n\nMusterantwort: Sie helfen, ein Ziel im Netzwerk zuzuordnen und Daten an das richtige Gerät\nzu schicken.\n\nb) Was ist der Unterschied zwischen Absender und Empfänger?\n\nMusterantwort: Der Absender schickt Daten, der Empfänger soll sie erhalten.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 28,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: Computer A sendet eine Information über ein Netzwerk an Computer B.\n\na) Welcher Computer ist Absender, welcher Empfänger? (4 Punkte)\n\nb) Wozu ist eine Zieladresse hilfreich? (4 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: Computer A sendet eine Information über ein Netzwerk an Computer B.\n\na) Welcher Computer ist Absender, welcher Empfänger?\n\nMusterantwort: A ist Absender und B ist Empfänger.\n\nb) Wozu ist eine Zieladresse hilfreich?\n\nMusterantwort: Damit die Daten dem richtigen Zielgerät im Netzwerk zugeordnet werden\nkönnen.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  },
  {
   "id": 5,
   "title": "Ein einfaches Heimnetzwerk",
   "text": "Lernabschnitt 5: Ein einfaches Heimnetzwerk\nErklärungstext - sorgfältig lesen (Richtwert: 12 Minuten)\n\nEin Heimnetzwerk besteht aus Geräten in einer Wohnung oder einem Haus, die\nmiteinander verbunden sind. Häufig verbindet ein Router das lokale Netzwerk mit\ndem Internet. Manche Geräte nutzen WLAN, andere ein Netzwerkkabel. Ein Switch\nkann mehrere kabelgebundene Geräte verbinden. Für die Kommunikation müssen die\nbeteiligten Geräte mit dem Netzwerk verbunden und als Ziele erreichbar sein.\n\nGrundbegriffe\nHeimnetzwerk: ein lokales Netzwerk zuhause.\n\nRouter: ein Gerät zum Verbinden des Heimnetzes mit anderen Netzwerken.\n\nWLAN-Gerät: ein Gerät, das drahtlos am Heimnetz teilnimmt.\n\nKabelgerät: ein Gerät, das über Netzwerkkabel verbunden ist.\n\nSwitch: ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte.\n\nKommunikation: das Übertragen von Daten zwischen verbundenen Geräten.\n\nSo hängen die Begriffe zusammen\nStell dir ein Heimnetz mit einem Router, einem Laptop und einem PC vor. Der Laptop\nkann über WLAN verbunden sein, der PC über ein Kabel. Beide sind dann Teilnehmer\neines lokalen Netzwerks. Der Router kann zusätzlich einen Zugang zum Internet\nbereitstellen. Das lokale Netz und der Internetzugang bleiben gedanklich zwei\nunterschiedliche Dinge. Fällt die Internetverbindung weg, muss das nicht automatisch\nbedeuten, dass alle lokalen Verbindungen verschwinden. Zeichne dir gedanklich die\nVerbindungen: Welche Geräte hängen im Heimnetz, und welche Verbindung führt aus\ndem Heimnetz hinaus?\n\nWichtig für die Aufgaben\nAlle Antworten zu den folgenden sieben Aufgaben stehen in den Erklärungen auf dieser und\ngegebenenfalls vorherigen Textseiten. Du kannst die Texte bei Bedarf erneut lesen. Die Aufgaben\nbeginnen bewusst auf einer neuen Seite.",
   "questions": [
    {
     "id": 29,
     "points": 2,
     "kind": "single",
     "prompt": "Eine Antwort ist richtig. Welche Aussage beschreibt „Switch“ richtig? Kreuze genau ein\nKästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Gerät zum Verbinden des Heimnetzes mit anderen Netzwerken"
      },
      {
       "id": "B",
       "label": "B) ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte"
      },
      {
       "id": "C",
       "label": "C) das Übertragen von Daten zwischen verbundenen Geräten"
      }
     ],
     "items": [],
     "answers": [
      "B"
     ],
     "solution": "Richtig: B) ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte\n\nBegründung: Das ist die im Text erklärte Bedeutung von Switch."
    },
    {
     "id": 30,
     "points": 4,
     "kind": "multi",
     "prompt": "Zwei Antworten sind richtig. Kreuze genau zwei Kästchen an.",
     "options": [
      {
       "id": "A",
       "label": "A) Ein Laptop kann über WLAN am Heimnetz teilnehmen."
      },
      {
       "id": "B",
       "label": "B) Ein Gerät mit Netzwerkkabel kann niemals Teil des Heimnetzes sein."
      },
      {
       "id": "C",
       "label": "C) Ein Router kann den Internetzugang bereitstellen."
      },
      {
       "id": "D",
       "label": "D) Ein Heimnetzwerk besteht immer nur aus genau einem Gerät."
      }
     ],
     "items": [],
     "answers": [
      "A",
      "C"
     ],
     "solution": "Richtig sind: A) Ein Laptop kann über WLAN am Heimnetz teilnehmen. / C) Ein Router kann\nden Internetzugang bereitstellen.\n\nBewertung: Je richtig gesetztem Kreuz 2 Punkte. Für jedes zusätzliche falsche Kreuz 1 Punkt Abzug;\nmindestens 0 Punkte. Die zwei richtigen Antworten sind ausdrücklich im Text erklärt."
    },
    {
     "id": 31,
     "points": 4,
     "kind": "tf",
     "prompt": "Richtig oder falsch? Kreuze bei jeder Aussage genau ein Kästchen an.",
     "options": [
      {
       "id": "Richtig",
       "label": "Richtig"
      },
      {
       "id": "Falsch",
       "label": "Falsch"
      }
     ],
     "items": [
      "Heimnetzwerk bedeutet: ein lokales Netzwerk zuhause.",
      "Router bedeutet: ein Gerät, das über Netzwerkkabel verbunden ist.",
      "Switch bedeutet: ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte.",
      "Kabelgerät bedeutet: ein Gerät, das drahtlos am Heimnetz teilnimmt."
     ],
     "answers": [
      "Richtig",
      "Falsch",
      "Richtig",
      "Falsch"
     ],
     "solution": "1. Richtig: Heimnetzwerk bedeutet: ein lokales Netzwerk zuhause.\n\n2. Falsch: Router bedeutet: ein Gerät, das über Netzwerkkabel verbunden ist.\n\n3. Richtig: Switch bedeutet: ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte.\n\n4. Falsch: Kabelgerät bedeutet: ein Gerät, das drahtlos am Heimnetz teilnimmt.\n\nBewertung: je richtige Zuordnung 1 Punkt. Die falschen Aussagen vertauschen oder verfälschen die\nim Text erläuterten Begriffe."
    },
    {
     "id": 32,
     "points": 4,
     "kind": "gap",
     "prompt": "Setze den passenden Begriff in jede Lücke. Jeder Begriff aus der Wortliste darf höchstens\neinmal verwendet werden. Zwei Wörter bleiben übrig.",
     "options": [
      {
       "id": "Heimnetzwerk",
       "label": "Heimnetzwerk"
      },
      {
       "id": "Router",
       "label": "Router"
      },
      {
       "id": "WLAN-Gerät",
       "label": "WLAN-Gerät"
      },
      {
       "id": "Kabelgerät",
       "label": "Kabelgerät"
      },
      {
       "id": "Switch",
       "label": "Switch"
      },
      {
       "id": "Kommunikation",
       "label": "Kommunikation"
      }
     ],
     "items": [
      "… - Begriff für: ein Gerät, das drahtlos am Heimnetz teilnimmt",
      "… - Begriff für: ein Gerät zur Verbindung mehrerer lokaler Kabelgeräte",
      "… - Begriff für: ein Gerät zum Verbinden des Heimnetzes mit anderen Netzwerken",
      "… - Begriff für: das Übertragen von Daten zwischen verbundenen Geräten"
     ],
     "answers": [
      "WLAN-Gerät",
      "Switch",
      "Router",
      "Kommunikation"
     ],
     "solution": "Einzutragen sind: 1. WLAN-Gerät; 2. Switch; 3. Router; 4. Kommunikation.\n\nBewertung: 1 Punkt pro richtigem Begriff. Zwei Begriffe aus der Wortliste werden nicht eingesetzt."
    },
    {
     "id": 33,
     "points": 4,
     "kind": "match",
     "prompt": "Ordne jeder Bezeichnung 1-4 die richtige Erklärung A-D zu. Schreibe jeweils einen\nBuchstaben in die Lücke.",
     "options": [
      {
       "id": "A",
       "label": "A) ein Gerät, das über Netzwerkkabel verbunden ist"
      },
      {
       "id": "B",
       "label": "B) ein lokales Netzwerk zuhause"
      },
      {
       "id": "C",
       "label": "C) das Übertragen von Daten zwischen verbundenen Geräten"
      },
      {
       "id": "D",
       "label": "D) ein Gerät zum Verbinden des Heimnetzes mit anderen Netzwerken"
      }
     ],
     "items": [
      "Heimnetzwerk: …",
      "Router: …",
      "Kabelgerät: …",
      "Kommunikation: …"
     ],
     "answers": [
      "B",
      "D",
      "A",
      "C"
     ],
     "solution": "Zuordnung: 1 → B; 2 → D; 3 → A; 4 → C.\n\nAusgeschrieben: Heimnetzwerk - ein lokales Netzwerk zuhause; Router - ein Gerät zum Verbinden\ndes Heimnetzes mit anderen Netzwerken; Kabelgerät - ein Gerät, das über Netzwerkkabel\nverbunden ist; Kommunikation - das Übertragen von Daten zwischen verbundenen Geräten.\n\nBewertung: je richtige Zuordnung 1 Punkt."
    },
    {
     "id": 34,
     "points": 6,
     "kind": "open",
     "prompt": "Antworte in eigenen Worten. Bearbeite a) und b).\n\na) Beschreibe den Aufbau eines einfachen Heimnetzwerks. (3 Punkte)\n\nb) Warum sind Heimnetzwerk und Internetzugang nicht dasselbe? (3 Punkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "a) Beschreibe den Aufbau eines einfachen Heimnetzwerks.\n\nMusterantwort: Zum Beispiel ein Router, ein PC per Netzwerkkabel und ein Laptop per\nWLAN; alle gehören zum lokalen Netzwerk.\n\nb) Warum sind Heimnetzwerk und Internetzugang nicht dasselbe?\n\nMusterantwort: Das Heimnetz verbindet lokale Geräte; der Internetzugang verbindet dieses\nNetz mit weiteren Netzen.\n\nBewertung: je 3 Punkte für eine fachlich vollständige Erklärung; 1-2 Punkte bei teilweise richtiger\nAntwort. Sinngleiche eigene Formulierungen zählen."
    },
    {
     "id": 35,
     "points": 8,
     "kind": "open",
     "prompt": "Alltagssituation: In einer Wohnung sind ein Laptop per WLAN und ein PC per Kabel mit dem\nRouter verbunden.\n\na) Welche zwei Verbindungsarten kommen hier vor? (4 Punkte)\n\nb) Was ist der Unterschied zwischen der lokalen Verbindung und dem Internetzugang? (4\nPunkte)",
     "options": [],
     "items": [
      "Antwort a)",
      "Antwort b)"
     ],
     "answers": [],
     "solution": "Situation: In einer Wohnung sind ein Laptop per WLAN und ein PC per Kabel mit dem\nRouter verbunden.\n\na) Welche zwei Verbindungsarten kommen hier vor?\n\nMusterantwort: WLAN beim Laptop und Netzwerkkabel beim PC.\n\nb) Was ist der Unterschied zwischen der lokalen Verbindung und dem Internetzugang?\n\nMusterantwort: Lokal können die Geräte im Heimnetz kommunizieren; über den Router kann\ndas Netz zusätzlich das Internet erreichen.\n\nBewertung: je 4 Punkte für die richtige Zuordnung und eine passende Erklärung; je nach\nVollständigkeit 1-3 Teilpunkte. Sinngleiche Lösungen und ebenfalls im Erklärungstext genannte\npassende Beispiele sind zulässig."
    }
   ],
   "math": []
  }
 ]
}
"""########,
########"""
{
 "id": 5,
 "title": "Grundlagen wiederholen",
 "sections": [
  {
   "id": 1,
   "title": "Computer und Geräte",
   "text": "Hardware sind die Teile eines Computers, die du anfassen kannst. Software sind Programme. Mit der Tastatur gibst du Daten ein. Der Bildschirm zeigt Informationen an. Ein Drucker gibt Informationen auf Papier aus. Eine SSD speichert Dateien dauerhaft. Der Arbeitsspeicher (RAM) hält Daten vorübergehend bereit, während Programme laufen.\n\nBeispiel\nWenn du einen Text schreibst, benutzt du die Tastatur (Eingabe), ein Schreibprogramm (Software) und den Bildschirm (Ausgabe).",
   "questions": [
    {
     "id": 1,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist Hardware?",
     "options": [
      {
       "id": "0",
       "label": "Ein Browser"
      },
      {
       "id": "1",
       "label": "Eine Tastatur"
      },
      {
       "id": "2",
       "label": "Eine Textdatei"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Eine Tastatur ist ein physisches Gerät."
    },
    {
     "id": 2,
     "points": 4,
     "kind": "single",
     "prompt": "Welches Gerät dient zur Ausgabe?",
     "options": [
      {
       "id": "0",
       "label": "Bildschirm"
      },
      {
       "id": "1",
       "label": "Maus"
      },
      {
       "id": "2",
       "label": "Tastatur"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Der Bildschirm zeigt Informationen an."
    },
    {
     "id": 3,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist Software?",
     "options": [
      {
       "id": "0",
       "label": "Ein Netzwerkkabel"
      },
      {
       "id": "1",
       "label": "Eine SSD"
      },
      {
       "id": "2",
       "label": "Ein Schreibprogramm"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Programme gehören zur Software."
    },
    {
     "id": 4,
     "points": 4,
     "kind": "single",
     "prompt": "Wo bleiben Dateien nach dem Ausschalten gespeichert?",
     "options": [
      {
       "id": "0",
       "label": "Auf der SSD"
      },
      {
       "id": "1",
       "label": "Nur im RAM"
      },
      {
       "id": "2",
       "label": "Auf der Tastatur"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Die SSD speichert Daten dauerhaft."
    },
    {
     "id": 5,
     "points": 4,
     "kind": "single",
     "prompt": "Wofür ist RAM da?",
     "options": [
      {
       "id": "0",
       "label": "Zum Drucken"
      },
      {
       "id": "1",
       "label": "Zum vorübergehenden Bereithalten von Daten"
      },
      {
       "id": "2",
       "label": "Zum Anzeigen von Bildern auf Papier"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Der RAM hält Arbeitsdaten vorübergehend bereit."
    }
   ],
   "math": [
    {
     "id": 1,
     "prompt": "7 + 8",
     "answer": 15
    },
    {
     "id": 2,
     "prompt": "20 − 6",
     "answer": 14
    },
    {
     "id": 3,
     "prompt": "3 × 4",
     "answer": 12
    },
    {
     "id": 4,
     "prompt": "18 ÷ 3",
     "answer": 6
    },
    {
     "id": 5,
     "prompt": "10 + 12",
     "answer": 22
    }
   ]
  },
  {
   "id": 2,
   "title": "Dateien und Ordner",
   "text": "Eine Datei enthält Informationen, zum Beispiel Text oder Bilder. Ordner helfen beim Sortieren von Dateien. Eine Dateiendung wie .pdf, .jpg oder .txt gibt einen Hinweis auf den Dateityp. Kopieren erzeugt eine weitere Datei am Zielort; das Original bleibt erhalten. Verschieben bringt eine Datei an einen anderen Ort. Beim Löschen kann eine Datei verloren gehen.\n\nBeispiel\nDu kopierst bericht.pdf in einen Sicherungsordner. Die ursprüngliche Datei bleibt im ersten Ordner.",
   "questions": [
    {
     "id": 6,
     "points": 4,
     "kind": "single",
     "prompt": "Wozu dienen Ordner?",
     "options": [
      {
       "id": "0",
       "label": "Zum Sortieren"
      },
      {
       "id": "1",
       "label": "Zum Laden des Akkus"
      },
      {
       "id": "2",
       "label": "Zum Drucken"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Ordner helfen beim Organisieren von Dateien."
    },
    {
     "id": 7,
     "points": 4,
     "kind": "single",
     "prompt": "Welche Endung gehört typischerweise zu einer PDF-Datei?",
     "options": [
      {
       "id": "0",
       "label": ".jpg"
      },
      {
       "id": "1",
       "label": ".pdf"
      },
      {
       "id": "2",
       "label": ".txt"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": ".pdf kennzeichnet PDF-Dateien."
    },
    {
     "id": 8,
     "points": 4,
     "kind": "single",
     "prompt": "Was passiert beim Kopieren in einen anderen Ordner?",
     "options": [
      {
       "id": "0",
       "label": "Die Originaldatei wird immer gelöscht"
      },
      {
       "id": "1",
       "label": "Der Bildschirm wird ausgeschaltet"
      },
      {
       "id": "2",
       "label": "Das Original bleibt erhalten"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Kopieren erzeugt eine weitere Datei."
    },
    {
     "id": 9,
     "points": 4,
     "kind": "single",
     "prompt": "Was bedeutet Verschieben?",
     "options": [
      {
       "id": "0",
       "label": "Die Datei wechselt den Ort"
      },
      {
       "id": "1",
       "label": "Die Datei wird immer umbenannt"
      },
      {
       "id": "2",
       "label": "Die Datei wird gedruckt"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Beim Verschieben wechselt die Datei den Speicherort."
    },
    {
     "id": 10,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist eine sinnvolle Handlung vor dem Löschen wichtiger Dateien?",
     "options": [
      {
       "id": "0",
       "label": "Computer ausschalten"
      },
      {
       "id": "1",
       "label": "Eine Sicherung erstellen"
      },
      {
       "id": "2",
       "label": "Den Monitor abziehen"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Eine Sicherung kann vor Datenverlust schützen."
    }
   ],
   "math": [
    {
     "id": 1,
     "prompt": "9 + 6",
     "answer": 15
    },
    {
     "id": 2,
     "prompt": "25 − 8",
     "answer": 17
    },
    {
     "id": 3,
     "prompt": "5 × 3",
     "answer": 15
    },
    {
     "id": 4,
     "prompt": "24 ÷ 4",
     "answer": 6
    },
    {
     "id": 5,
     "prompt": "14 + 5",
     "answer": 19
    }
   ]
  },
  {
   "id": 3,
   "title": "Internet und Netzwerk",
   "text": "Ein Netzwerk verbindet Geräte, damit sie Daten austauschen können. WLAN verbindet Geräte drahtlos mit einem lokalen Netzwerk. Ein Netzwerkkabel ermöglicht eine Verbindung über Kabel. Ein Router verbindet Netzwerke und ermöglicht zu Hause meist den Zugang zum Internet. Das Internet ist ein weltweiter Verbund von Netzwerken. Ein Browser ist ein Programm zum Öffnen von Webseiten.\n\nBeispiel\nDein Tablet verbindet sich per WLAN mit dem Router. Über den Internetzugang kannst du eine Webseite im Browser öffnen.",
   "questions": [
    {
     "id": 11,
     "points": 4,
     "kind": "single",
     "prompt": "Was verbindet Geräte zum Datenaustausch?",
     "options": [
      {
       "id": "0",
       "label": "Ein Papierkorb"
      },
      {
       "id": "1",
       "label": "Ein Texteditor"
      },
      {
       "id": "2",
       "label": "Ein Netzwerk"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Ein Netzwerk ermöglicht Datenaustausch zwischen Geräten."
    },
    {
     "id": 12,
     "points": 4,
     "kind": "single",
     "prompt": "Was bedeutet WLAN?",
     "options": [
      {
       "id": "0",
       "label": "Drahtloses lokales Netzwerk"
      },
      {
       "id": "1",
       "label": "Ein Drucker"
      },
      {
       "id": "2",
       "label": "Ein USB-Stick"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "WLAN verwendet Funk statt eines Netzwerkkabels."
    },
    {
     "id": 13,
     "points": 4,
     "kind": "single",
     "prompt": "Was nutzt du zum Öffnen einer Webseite?",
     "options": [
      {
       "id": "0",
       "label": "Ein Netzteil"
      },
      {
       "id": "1",
       "label": "Einen Browser"
      },
      {
       "id": "2",
       "label": "Einen Papierkorb"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Ein Browser zeigt Webseiten an."
    },
    {
     "id": 14,
     "points": 4,
     "kind": "single",
     "prompt": "Welches Gerät verbindet zu Hause meist das Heimnetz mit dem Internet?",
     "options": [
      {
       "id": "0",
       "label": "Tastatur"
      },
      {
       "id": "1",
       "label": "Bildschirm"
      },
      {
       "id": "2",
       "label": "Router"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Der Router verbindet Netzwerke."
    },
    {
     "id": 15,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist das Internet?",
     "options": [
      {
       "id": "0",
       "label": "Ein weltweiter Verbund von Netzwerken"
      },
      {
       "id": "1",
       "label": "Ein einzelner Ordner"
      },
      {
       "id": "2",
       "label": "Eine Tastatur"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Das Internet besteht aus vielen verbundenen Netzwerken."
    }
   ],
   "math": [
    {
     "id": 1,
     "prompt": "8 + 9",
     "answer": 17
    },
    {
     "id": 2,
     "prompt": "30 − 12",
     "answer": 18
    },
    {
     "id": 3,
     "prompt": "4 × 6",
     "answer": 24
    },
    {
     "id": 4,
     "prompt": "20 ÷ 5",
     "answer": 4
    },
    {
     "id": 5,
     "prompt": "16 + 7",
     "answer": 23
    }
   ]
  },
  {
   "id": 4,
   "title": "Sicher am Computer",
   "text": "Verwende lange, unterschiedliche Passwörter für verschiedene Konten. Gib deine Passwörter nicht weiter. Bei der Zwei-Faktor-Anmeldung ist neben dem Passwort ein weiterer Nachweis nötig, etwa eine Bestätigung am Handy. Updates können Sicherheitslücken schließen. Phishing ist der Versuch, dich mit falschen Nachrichten zur Preisgabe von Daten zu verleiten. Backups sind Sicherungskopien wichtiger Daten.\n\nBeispiel\nEine unbekannte E-Mail fordert dein Passwort. Öffne keinen verdächtigen Link und prüfe den Absender über einen bekannten, vertrauenswürdigen Weg.",
   "questions": [
    {
     "id": 16,
     "points": 4,
     "kind": "single",
     "prompt": "Wie sollten Passwörter sein?",
     "options": [
      {
       "id": "0",
       "label": "Überall gleich"
      },
      {
       "id": "1",
       "label": "Lang und für jedes Konto unterschiedlich"
      },
      {
       "id": "2",
       "label": "Öffentlich bekannt"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Lange, einzigartige Passwörter erhöhen die Sicherheit."
    },
    {
     "id": 17,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist Phishing?",
     "options": [
      {
       "id": "0",
       "label": "Ein Sicherungsordner"
      },
      {
       "id": "1",
       "label": "Ein normaler Neustart"
      },
      {
       "id": "2",
       "label": "Ein Täuschungsversuch, um Daten zu bekommen"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Phishing nutzt täuschende Nachrichten oder Webseiten."
    },
    {
     "id": 18,
     "points": 4,
     "kind": "single",
     "prompt": "Warum sind Updates wichtig?",
     "options": [
      {
       "id": "0",
       "label": "Sie können Sicherheitslücken schließen"
      },
      {
       "id": "1",
       "label": "Sie machen Passwörter öffentlich"
      },
      {
       "id": "2",
       "label": "Sie löschen immer alle Daten"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Updates können bekannte Sicherheitsprobleme beheben."
    },
    {
     "id": 19,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist ein Backup?",
     "options": [
      {
       "id": "0",
       "label": "Ein Bildschirm"
      },
      {
       "id": "1",
       "label": "Eine Sicherungskopie"
      },
      {
       "id": "2",
       "label": "Ein Browser"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Ein Backup ist eine Sicherungskopie."
    },
    {
     "id": 20,
     "points": 4,
     "kind": "single",
     "prompt": "Was ist ein Beispiel für einen zweiten Anmeldenachweis?",
     "options": [
      {
       "id": "0",
       "label": "Die Farbe des PCs"
      },
      {
       "id": "1",
       "label": "Der Dateiname"
      },
      {
       "id": "2",
       "label": "Eine Bestätigung am Handy"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Ein weiterer Nachweis schützt die Anmeldung zusätzlich."
    }
   ],
   "math": [
    {
     "id": 1,
     "prompt": "12 + 8",
     "answer": 20
    },
    {
     "id": 2,
     "prompt": "22 − 7",
     "answer": 15
    },
    {
     "id": 3,
     "prompt": "2 × 9",
     "answer": 18
    },
    {
     "id": 4,
     "prompt": "36 ÷ 6",
     "answer": 6
    },
    {
     "id": 5,
     "prompt": "11 + 13",
     "answer": 24
    }
   ]
  },
  {
   "id": 5,
   "title": "Einfache Fehlersuche",
   "text": "Wenn etwas nicht funktioniert, prüfe zuerst einfache Ursachen. Ist das Gerät eingeschaltet? Sind die Kabel angeschlossen? Ist die richtige Einstellung gewählt? Prüfe jeweils nur eine Sache und teste danach erneut. Ein Neustart kann manche Probleme beheben; speichere vorher offene Arbeit. Wenn du nicht weiterkommst, beschreibe den Fehler genau und hole Hilfe.\n\nBeispiel\nEin Drucker druckt nicht. Prüfe, ob er eingeschaltet ist und ob Papier vorhanden ist. Teste danach erneut.",
   "questions": [
    {
     "id": 21,
     "points": 4,
     "kind": "single",
     "prompt": "Der Bildschirm bleibt schwarz. Was prüfst du zuerst?",
     "options": [
      {
       "id": "0",
       "label": "Strom und Anschluss"
      },
      {
       "id": "1",
       "label": "Alle Dateien löschen"
      },
      {
       "id": "2",
       "label": "Windows neu installieren"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Einfache Ursachen wie Strom und Kabel zuerst prüfen."
    },
    {
     "id": 22,
     "points": 4,
     "kind": "single",
     "prompt": "Was sollte vor einem Neustart passieren?",
     "options": [
      {
       "id": "0",
       "label": "Passwort veröffentlichen"
      },
      {
       "id": "1",
       "label": "Offene Arbeit speichern"
      },
      {
       "id": "2",
       "label": "Alle Programme löschen"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Speichern schützt ungesicherte Arbeit."
    },
    {
     "id": 23,
     "points": 4,
     "kind": "single",
     "prompt": "Wie gehst du bei der Fehlersuche vor?",
     "options": [
      {
       "id": "0",
       "label": "Alles gleichzeitig ändern"
      },
      {
       "id": "1",
       "label": "Zufällig Einstellungen ändern"
      },
      {
       "id": "2",
       "label": "Eine Sache prüfen und erneut testen"
      }
     ],
     "items": [],
     "answers": [
      "2"
     ],
     "solution": "Einzelne Tests helfen, die Ursache zu finden."
    },
    {
     "id": 24,
     "points": 4,
     "kind": "single",
     "prompt": "Was prüfst du bei einem Drucker ohne Ausdruck?",
     "options": [
      {
       "id": "0",
       "label": "Ob Papier vorhanden ist"
      },
      {
       "id": "1",
       "label": "Ob das Wetter schön ist"
      },
      {
       "id": "2",
       "label": "Ob die Maus blinkt"
      }
     ],
     "items": [],
     "answers": [
      "0"
     ],
     "solution": "Fehlendes Papier ist eine mögliche Ursache."
    },
    {
     "id": 25,
     "points": 4,
     "kind": "single",
     "prompt": "Was hilft dem IT-Support?",
     "options": [
      {
       "id": "0",
       "label": "Nur „geht nicht“ sagen"
      },
      {
       "id": "1",
       "label": "Den Fehler und bisherige Tests genau beschreiben"
      },
      {
       "id": "2",
       "label": "Den Fehler verschweigen"
      }
     ],
     "items": [],
     "answers": [
      "1"
     ],
     "solution": "Eine genaue Beschreibung erleichtert die Fehlersuche."
    }
   ],
   "math": [
    {
     "id": 1,
     "prompt": "15 + 6",
     "answer": 21
    },
    {
     "id": 2,
     "prompt": "40 − 15",
     "answer": 25
    },
    {
     "id": 3,
     "prompt": "5 × 5",
     "answer": 25
    },
    {
     "id": 4,
     "prompt": "28 ÷ 7",
     "answer": 4
    },
    {
     "id": 5,
     "prompt": "18 + 4",
     "answer": 22
    }
   ]
  }
 ]
}
"""########
    ]
}
