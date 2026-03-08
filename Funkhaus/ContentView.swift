import SwiftUI
import UIKit
import Combine
import WebKit
import AVKit
import AVFoundation

#if canImport(Foundation)
import Foundation
#endif

// MARK: - Brand Colors
private enum Brand {
    // Adjust these to match funkhaus.music brand palette
    static let primary = Color(red: 250/255, green: 114/255, blue: 0.10) // #FA7210
    static let secondary = Color(red: 0.10, green: 0.10, blue: 0.10) // Near-black text
    static let background = Color(red: 240/255, green: 238/255, blue: 233/255) // #F0EEE9
    static let subtle = Color(red: 0.92, green: 0.92, blue: 0.92) // Light gray surfaces
}

// MARK: - Practice Session Model
struct PracticeSession: Codable, Identifiable {
    let id: UUID
    let date: Date
    let duration: Int // in seconds
    let prompt: String? // The music prompt used for this session
    
    init(id: UUID = UUID(), date: Date = Date(), duration: Int, prompt: String? = nil) {
        self.id = id
        self.date = date
        self.duration = duration
        self.prompt = prompt
    }
    
    var durationMinutes: Int {
        duration / 60
    }
    
    var formattedDuration: String {
        let minutes = duration / 60
        let seconds = duration % 60
        if seconds > 0 {
            return "\(minutes)m \(seconds)s"
        }
        return "\(minutes) min"
    }
}

// MARK: - Calendar Event Model
struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let location: String?
    let description: String?
    
    var isUpcoming: Bool {
        startDate > Date()
    }
    
    var isPast: Bool {
        endDate < Date()
    }
    
    var isToday: Bool {
        Calendar.current.isDateInToday(startDate)
    }
    
    var formattedTime: String {
        let formatter = DateFormatter()
        formatter.timeStyle = .short
        return "\(formatter.string(from: startDate)) - \(formatter.string(from: endDate))"
    }
    
    var dayOfWeek: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEE"
        return formatter.string(from: startDate)
    }
    
    var dayNumber: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "d"
        return formatter.string(from: startDate)
    }
}

// MARK: - Calendar Event Loader
@MainActor
class CalendarEventLoader: ObservableObject {
    @Published var events: [CalendarEvent] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private let calendarURL = "https://calendar.google.com/calendar/ical/c_b5865cfc766d59dd7799c1ff6df8d8a3b193f6693d1363406f90ec1694fad2a6%40group.calendar.google.com/public/basic.ics"
    
    func loadEvents() async {
        isLoading = true
        errorMessage = nil
        
        guard let url = URL(string: calendarURL) else {
            errorMessage = "Invalid calendar URL"
            isLoading = false
            return
        }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let icsString = String(data: data, encoding: .utf8) ?? ""
            let parsedEvents = parseICS(icsString)
            self.events = parsedEvents.sorted { $0.startDate < $1.startDate }
            isLoading = false
        } catch {
            errorMessage = "Failed to load events"
            isLoading = false
        }
    }
    
    private func parseICS(_ icsString: String) -> [CalendarEvent] {
        var events: [CalendarEvent] = []
        let lines = icsString.components(separatedBy: .newlines)
        
        var currentEvent: [String: String] = [:]
        var inEvent = false
        var currentKey: String?
        
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            
            if trimmed == "BEGIN:VEVENT" {
                inEvent = true
                currentEvent = [:]
                currentKey = nil
            } else if trimmed == "END:VEVENT" {
                inEvent = false
                currentKey = nil
                if let event = createEvent(from: currentEvent) {
                    events.append(event)
                }
            } else if inEvent {
                if trimmed.first == " " && currentKey != nil {
                    let continuation = String(trimmed.dropFirst())
                    currentEvent[currentKey!] = (currentEvent[currentKey!] ?? "") + continuation
                } else if let colonIndex = trimmed.firstIndex(of: ":") {
                    let key = String(trimmed[..<colonIndex])
                    let value = String(trimmed[trimmed.index(after: colonIndex)...])
                    currentEvent[key] = value
                    currentKey = key
                }
            }
        }
        
        return events
    }
    
    private func createEvent(from data: [String: String]) -> CalendarEvent? {
        guard let uid = data["UID"],
              let summary = data["SUMMARY"],
              let dtStart = data["DTSTART"] ?? data["DTSTART;VALUE=DATE"],
              let dtEnd = data["DTEND"] ?? data["DTEND;VALUE=DATE"] else {
            return nil
        }
        
        guard let startDate = parseDate(dtStart),
              let endDate = parseDate(dtEnd) else {
            return nil
        }
        
        let cleanDescription = data["DESCRIPTION"]?
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\,", with: ",")
            .replacingOccurrences(of: "\\;", with: ";")
            .replacingOccurrences(of: "\\\\", with: "\\")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        
        return CalendarEvent(
            id: uid,
            title: summary,
            startDate: startDate,
            endDate: endDate,
            location: data["LOCATION"],
            description: cleanDescription
        )
    }
    
    private func parseDate(_ dateString: String) -> Date? {
        let cleanString = dateString.replacingOccurrences(of: "TZID=America/Los_Angeles:", with: "")
        let formatter = DateFormatter()
        
        formatter.dateFormat = "yyyyMMdd'T'HHmmss"
        if let date = formatter.date(from: cleanString) {
            return date
        }
        
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        if let date = formatter.date(from: cleanString) {
            return date
        }
        
        formatter.dateFormat = "yyyyMMdd"
        if let date = formatter.date(from: cleanString) {
            return date
        }
        
        return nil
    }
}

// MARK: - Practice Quotes
struct PracticeQuote {
    let text: String
    let author: String
    
    var formatted: String {
        "\(text)\n\n— \(author)"
    }
}

struct PracticeQuotes {
    static let all: [PracticeQuote] = [
        PracticeQuote(text: "The most important thing is to keep the important thing the important thing.", author: "Quincy Jones"),
        PracticeQuote(text: "You don't want to be the best. You want to be the only.", author: "Rick Rubin"),
        PracticeQuote(text: "The space between the notes is as important as the notes themselves.", author: "Rick Rubin"),
        PracticeQuote(text: "Don't make it perfect, make it great.", author: "Timbaland"),
        PracticeQuote(text: "A great record is a record that when you hear it, you think, 'I wish I made that.'", author: "Pharrell Williams"),
        PracticeQuote(text: "The best songs are the ones that you can't imagine not existing.", author: "Max Martin"),
        PracticeQuote(text: "If you're not making mistakes, you're not trying hard enough.", author: "Finneas"),
        PracticeQuote(text: "The mix is 80 percent arrangement.", author: "Andrew Scheps"),
        PracticeQuote(text: "Every song should sound different. If they all sound the same, you're not trying.", author: "Butch Vig"),
        PracticeQuote(text: "Less is more, but make sure the 'less' is really good.", author: "George Martin"),
        PracticeQuote(text: "The goal is to sound like yourself, not like your influences.", author: "Steve Albini"),
        PracticeQuote(text: "A great production makes the artist sound like the best version of themselves.", author: "Sylvia Massy"),
        PracticeQuote(text: "If it sounds good, it is good.", author: "Duke Ellington"),
        PracticeQuote(text: "The emotion is more important than the perfection.", author: "Jack Antonoff"),
        PracticeQuote(text: "Always record. You never know when magic will happen.", author: "Dr. Dre"),
        PracticeQuote(text: "The pocket is everything. If the groove isn't right, nothing else matters.", author: "Questlove"),
        PracticeQuote(text: "Make bold choices. Timid production is forgettable production.", author: "Danger Mouse"),
        PracticeQuote(text: "The best records are the ones where you can hear the room.", author: "Glyn Johns"),
        PracticeQuote(text: "Trust your instincts. Your first reaction is usually the right one.", author: "Linda Perry"),
        PracticeQuote(text: "Don't over-think it. Music is meant to be felt, not analyzed.", author: "Mark Ronson"),
        PracticeQuote(text: "A good song will work on an acoustic guitar. Everything else is decoration.", author: "T Bone Burnett"),
        PracticeQuote(text: "The compressor is the most important tool in your arsenal.", author: "Bob Clearmountain"),
        PracticeQuote(text: "Your limitations are your superpowers.", author: "Brian Eno"),
        PracticeQuote(text: "The best records have accidents in them.", author: "Nigel Godrich"),
        PracticeQuote(text: "Don't polish the soul out of it.", author: "Tchad Blake"),
        PracticeQuote(text: "Every sound should have a reason for being there.", author: "Imogen Heap"),
        PracticeQuote(text: "The best mixes are invisible. You don't notice the production, you feel it.", author: "Chris Lord-Alge"),
        PracticeQuote(text: "If you're comfortable, you're not growing.", author: "Skrillex"),
        PracticeQuote(text: "The kick and the bass are the foundation. Get that right first.", author: "Larry Gold"),
        PracticeQuote(text: "A great producer knows when to do nothing.", author: "Tony Visconti"),
        PracticeQuote(text: "Compression is attitude.", author: "Michael Brauer"),
        PracticeQuote(text: "The vocal is king. Everything else is there to support it.", author: "Dave Pensado"),
        PracticeQuote(text: "Don't fix it in the mix. Fix it at the source.", author: "Eddie Kramer"),
        PracticeQuote(text: "The best sounds come from happy accidents.", author: "William Orbit"),
        PracticeQuote(text: "If you can hum it, it's a hit.", author: "LA Reid"),
        PracticeQuote(text: "The arrangement is the song. The mix is the presentation.", author: "Flood"),
        PracticeQuote(text: "Always be ready to hit record. Magic doesn't announce itself.", author: "Rick Hall"),
        PracticeQuote(text: "The difference between good and great is in the details.", author: "Alan Parsons"),
        PracticeQuote(text: "Don't be afraid to break the rules. That's where innovation lives.", author: "Sophie"),
        PracticeQuote(text: "A great bassline can make or break a song.", author: "Nile Rodgers"),
        PracticeQuote(text: "The best records feel like they could only exist in that moment.", author: "Daniel Lanois"),
        PracticeQuote(text: "Automation is where you add the humanity back in.", author: "Manny Marroquin"),
        PracticeQuote(text: "If it moves you, it will move someone else.", author: "Arif Mardin"),
        PracticeQuote(text: "The song tells you what it needs. You just have to listen.", author: "Ethan Johns"),
        PracticeQuote(text: "Great production is about serving the song, not showing off.", author: "Joe Boyd"),
        PracticeQuote(text: "The low end is where the power lives.", author: "Young Guru"),
        PracticeQuote(text: "Trust the process. The best ideas often come when you're not forcing them.", author: "Rostam Batmanglij"),
        PracticeQuote(text: "A great record makes you forget you're listening to music.", author: "Mitchell Froom"),
        PracticeQuote(text: "The best way to learn is to make a lot of bad songs.", author: "Diplo"),
        PracticeQuote(text: "Everything in its right place.", author: "Nigel Godrich")
    ]
    
    static func random() -> PracticeQuote {
        all.randomElement() ?? all[0]
    }
}

// MARK: - Music Prompts Manager
struct MusicPromptsManager {
    private static let prompts: [String] = [
        "Make a beat using only one sample",
        "Make a beat at 90 BPM",
        "Make a beat with no kick drum",
        "Make a melody using only three notes",
        "Make a track using only percussion",
        "Make a beat in a minor key",
        "Make a happy beat",
        "Make a sad beat",
        "Make a beat using only stock sounds",
        "Make a bassline first, then build around it",
        "Make a track using only audio clips (no MIDI)",
        "Make a track using only MIDI (no audio)",
        "Make a beat using a swing groove",
        "Make a beat in 3/4",
        "Make a beat using only one synth",
        "Make a beat using only found sounds",
        "Make a beat with a tempo over 140",
        "Make a beat with a tempo under 80",
        "Make a beat with no snare",
        "Make a beat using only noise sounds",
        "Make a chord progression first",
        "Make a drone track",
        "Make an ambient track",
        "Make a beat using only a piano sound",
        "Make a beat using only short sounds",
        "Make a beat using only long sounds",
        "Make a beat with heavy reverb",
        "Make a beat with no reverb",
        "Make a beat using delay as rhythm",
        "Make a beat using only one drum sound",
        "Make a beat in a genre you never use",
        "Make a loop that evolves over time",
        "Make a track using automation only",
        "Make a beat using random MIDI notes",
        "Make a beat using reversed sounds",
        "Make a beat using only distortion effects",
        "Make a beat using only filters",
        "Make a beat that builds but never drops",
        "Make a beat with a drop after 8 bars",
        "Make a beat inspired by a video game",
        "Make a beat inspired by a movie",
        "Make a beat inspired by rain",
        "Make a beat inspired by a city",
        "Make a beat inspired by space",
        "Make a beat inspired by a machine",
        "Make a beat inspired by a memory",
        "Make a beat using only odd rhythms",
        "Make a beat using polyrhythms",
        "Make a beat with call and response melody",
        "Make a beat with no melody",
        "Make a beat with only melody and no drums",
        "Make a beat using a vocal sample",
        "Make a beat using percussion from your desk",
        "Make a beat using only white noise",
        "Make a beat in the style of house",
        "Make a trap-style beat",
        "Make a beat in the style of techno",
        "Make a beat lo-fi",
        "Make ambient music",
        "Make dub music",
        "Make a beat in the style of drum and bass",
        "Make a beat that gets faster",
        "Make a beat that gets slower",
        "Make a beat that changes key",
        "Make a beat with only two tracks",
        "Make a beat with at least 10 tracks",
        "Make a beat with extreme panning",
        "Make a mono beat",
        "Make a beat with only dry sounds",
        "Make a beat using only sends for effects",
        "Make a beat with a bass drop",
        "Make a beat with a riser",
        "Make a beat with only one chord",
        "Make a beat with four chords",
        "Make a beat using only samples you record now",
        "Make a beat using a field recording",
        "Make a beat using only arpeggios",
        "Make a beat using only sustained pads",
        "Make a beat using only pluck sounds",
        "Make a beat using triplets",
        "Make a beat using dotted rhythms",
        "Make a beat with tempo automation",
        "Make a beat using only muted sounds",
        "Make a beat using only bright sounds",
        "Make a beat using only dark sounds",
        "Make a beat that loops perfectly",
        "Make a beat that never repeats",
        "Make a beat with a breakdown section",
        "Make a beat with only one bar loop",
        "Make a beat with a 16 bar structure",
        "Make a beat starting with effects first",
        "Make a beat starting with drums first",
        "Make a beat starting with chords first",
        "Make a beat starting with melody first",
        "Make a beat using presets you've never used",
        "Make a beat using your favorite presets",
        "Make a beat using extreme compression",
        "Make a beat with no compression",
        "Make a beat using saturation on everything",
        "Make a beat with silence gaps",
        "Make a beat you could perform live",
        "Make a beat using only percussion sounds",
        "Make a beat with only one note",
        "Make a beat using a new scale",
        "Make a beat using only samples from one song",
        "Make a beat with no quantization",
        "Make a beat with extreme quantization",
        "Make a beat with a long intro",
        "Make a beat that starts with bass",
        "Make a beat that starts with chords",
        "Make a beat that starts with drums",
        "Make a beat with a tempo of 100 BPM",
        "Make a beat with a tempo of 128 BPM",
        "Make a beat using only FM synthesis",
        "Make a beat using only wavetable sounds",
        "Make a beat using only analog style sounds",
        "Make a beat with a filtered drum loop",
        "Make a beat with only rimshots",
        "Make a beat using only claps",
        "Make a beat using only toms",
        "Make a beat using only hi hats",
        "Make a beat with an offbeat bassline",
        "Make a beat with syncopated chords",
        "Make a beat using only major chords",
        "Make a beat using only minor chords",
        "Make a beat using suspended chords",
        "Make a beat with a two chord loop",
        "Make a beat with a one bar bassline",
        "Make a beat with a four bar melody",
        "Make a beat with automation on every track",
        "Make a beat with a filter sweep build",
        "Make a beat with a long reverb tail",
        "Make a beat with a gated reverb",
        "Make a beat using sidechain compression",
        "Make a beat without sidechain compression",
        "Make a beat using only one effect",
        "Make a beat using only EQ",
        "Make a beat using only reverb",
        "Make a beat using only delay",
        "Make a beat using only chorus",
        "Make a beat using only saturation",
        "Make a beat with a stereo widening effect",
        "Make a beat entirely in mono first",
        "Make a beat and then reverse the entire track",
        "Make a beat using only reversed drums",
        "Make a beat using only reversed melody",
        "Make a beat with a halftime section",
        "Make a beat with a double time section",
        "Make a beat with a tempo change halfway",
        "Make a beat with a key change halfway",
        "Make a beat inspired by water",
        "Make a beat inspired by fire",
        "Make a beat inspired by wind",
        "Make a beat inspired by earth",
        "Make a beat inspired by night",
        "Make a beat inspired by morning",
        "Make a beat inspired by a train",
        "Make a beat inspired by a factory",
        "Make a beat inspired by a forest",
        "Make a beat inspired by a storm",
        "Make a beat using only sine waves",
        "Make a beat using only square waves",
        "Make a beat using only saw waves",
        "Make a beat using only triangle waves",
        "Make a beat using a step sequencer",
        "Make a beat using random velocity",
        "Make a beat using random note length",
        "Make a beat with very short notes",
        "Make a beat with very long notes",
        "Make a beat with only one velocity",
        "Make a beat with velocity variation",
        "Make a beat using only arpeggiators",
        "Make a beat with a broken chord pattern",
        "Make a beat with a walking bassline",
        "Make a beat with a pedal note",
        "Make a beat using only percussion loops",
        "Make a beat using only synth loops",
        "Make a beat using only vocal chops",
        "Make a beat using only noise risers",
        "Make a beat with a big drop",
        "Make a beat with no drop",
        "Make a beat that fades in",
        "Make a beat that fades out",
        "Make a beat that fades in and out",
        "Make a beat with silence in the middle",
        "Make a beat with a stop and restart",
        "Make a beat with a glitch effect",
        "Make a beat using stutter edits",
        "Make a beat with tape stop effect",
        "Make a beat with pitch bend melody",
        "Make a beat with pitch automation",
        "Make a beat using only pentatonic scale",
        "Make a beat using only chromatic notes",
        "Make a beat with dissonant chords",
        "Make a beat with very consonant chords",
        "Make a beat with a call and response rhythm",
        "Make a beat using only dotted notes",
        "Make a beat using only triplets",
        "Make a beat using only straight eighth notes",
        "Make a beat with a shuffle groove",
        "Make a beat with extreme swing",
        "Make a beat inspired by 1980s music",
        "Make a beat inspired by 1990s music",
        "Make a beat inspired by early electronic music",
        "Make a beat inspired by house music",
        "Make a beat inspired by techno",
        "Make a beat inspired by hip hop",
        "Make a beat inspired by ambient music",
        "Make a beat inspired by drum and bass",
        "Make a beat inspired by lo fi",
        "Make a beat inspired by synthwave",
        "Make a beat inspired by video game music",
        "Make a beat inspired by a commercial",
        "Make a beat inspired by a movie trailer",
        "Make a beat using only one chord inversion",
        "Make a beat with a moving bassline",
        "Make a beat using only root notes",
        "Make a beat using octave jumps",
        "Make a beat with a repeating motif",
        "Make a beat that evolves every 4 bars",
        "Make a beat that evolves every 8 bars",
        "Make a beat with automation on volume only",
        "Make a beat with automation on pan only",
        "Make a beat with automation on filter only",
        "Make a beat using extreme EQ cuts",
        "Make a beat using extreme EQ boosts",
        "Make a beat using only low sounds",
        "Make a beat using only mid sounds",
        "Make a beat using only high sounds",
        "Make a beat with a wide stereo image",
        "Make a beat with everything centered",
        "Make a beat with alternating left and right sounds",
        "Make a beat with a percussion solo section",
        "Make a beat with a bass solo section",
        "Make a beat with a melody solo section",
        "Make a beat with only three tracks total",
        "Make a beat with exactly five tracks",
        "Make a beat with exactly eight tracks",
        "Make a beat using a new plugin",
        "Make a beat using only built in devices",
        "Make a beat using only samples from today",
        "Make a beat using only sounds you record now",
        "Make a beat with a rhythm but no pitch",
        "Make a beat with pitch but no rhythm",
        "Make a beat with only sustained sounds",
        "Make a beat with only percussive sounds",
        "Make a beat with a repeating chord stab",
        "Make a beat with a long pad",
        "Make a beat with a pluck melody",
        "Make a beat with a distorted bass",
        "Make a beat with a clean bass",
        "Make a beat with a sub bass focus",
        "Make a beat with a bright lead",
        "Make a beat with a dark lead",
        "Make a beat with layered drums",
        "Make a beat with one drum loop only",
        "Make a beat with a drum fill every 4 bars",
        "Make a beat with a drum fill every 8 bars",
        "Make a beat with no drum fills",
        "Make a beat with a buildup every 16 bars",
        "Make a beat with a breakdown every 16 bars",
        "Make a beat with a simple arrangement",
        "Make a beat with a complex arrangement",
        "Make a beat with repeating automation",
        "Make a beat with random automation",
        "Make a beat with a repeating melody",
        "Make a beat with a changing melody",
        "Make a beat with a bass drone",
        "Make a beat with rhythmic bass",
        "Make a beat using only short loops",
        "Make a beat using only long loops",
        "Make a beat inspired by a color",
        "Make a beat inspired by a shape",
        "Make a beat inspired by a place",
        "Make a beat inspired by a person",
        "Make a beat inspired by traffic",
        "Make a beat inspired by a crowd",
        "Make a beat inspired by a clock",
        "Make a beat inspired by a heartbeat",
        "Make a beat with a heartbeat kick pattern",
        "Make a beat with a random drum pattern",
        "Make a beat with a simple four on the floor kick",
        "Make a beat with a broken beat rhythm",
        "Make a beat with syncopated drums",
        "Make a beat with straight drums",
        "Make a beat with a layered melody",
        "Make a beat with a single melody line",
        "Make a beat with a melody and harmony",
        "Make a beat with harmony only",
        "Make a beat with only rhythm and bass",
        "Make a beat with only melody and bass",
        "Make a beat with only chords and drums",
        "Make a beat with only chords and bass",
        "Make a beat using only muted notes",
        "Make a beat using only accented notes",
        "Make a beat with a slow attack pad",
        "Make a beat with a fast attack lead",
        "Make a beat using only presets starting with A",
        "Make a beat using only presets starting with S",
        "Make a beat using only presets starting with B",
        "Make a beat using only presets starting with P",
        "Make a beat with extreme reverb on one sound",
        "Make a beat with delay throws",
        "Make a beat with automation on reverb send",
        "Make a beat with automation on delay send",
        "Make a beat using only noise percussion",
        "Make a beat using only tonal percussion",
        "Make a beat with a rhythmic gate effect",
        "Make a beat with tremolo",
        "Make a beat with vibrato",
        "Make a beat with chorus on everything",
        "Make a beat with phaser on everything",
        "Make a beat with flanger on everything",
        "Make a beat using only one scale note per bar",
        "Make a beat with a rising bassline",
        "Make a beat with a falling bassline",
        "Make a beat with alternating bass notes",
        "Make a beat with a bassline and no chords",
        "Make a beat with chords and no bass",
        "Make a beat using only samples you already used before",
        "Make a beat using only brand new sounds",
        "Make a beat in 5/4",
        "Make a beat in 7/8",
        "Make a beat in an odd time signature",
        "Make a beat with a repeating rhythm but changing notes",
        "Make a beat with repeating notes but changing rhythm",
        "Make a beat with a rhythmic chord pattern",
        "Make a beat with a melodic chord pattern",
        "Make a beat using only one octave",
        "Make a beat spanning multiple octaves",
        "Make a beat with a very low melody",
        "Make a beat with a very high melody",
        "Make a beat with call and response drums",
        "Make a beat with call and response bass",
        "Make a beat with call and response melody",
        "Make a beat using only automation for movement",
        "Make a beat using only velocity for movement",
        "Make a beat using only note length for movement",
        "Make a beat with a repeating texture",
        "Make a beat with evolving texture",
        "Make a beat that gets louder over time",
        "Make a beat that gets quieter over time",
        "Make a beat with a sudden stop",
        "Make a beat with a sudden start",
        "Make a beat with a reversed intro",
        "Make a beat with a reversed ending",
        "Make a beat with only ambient textures",
        "Make a beat with rhythmic noise",
        "Make a beat with tonal noise",
        "Make a beat using only resampling",
        "Make a beat by resampling your own beat",
        "Make a beat using only one MIDI clip",
        "Make a beat using only one audio clip",
        "Make a beat with heavy sidechain pumping",
        "Make a beat with subtle sidechain",
        "Make a beat without any effects",
        "Make a beat with too many effects",
        "Make a beat with a very simple melody",
        "Make a beat with a complex melody",
        "Make a beat using only step input",
        "Make a beat played live on keyboard",
        "Make a beat played live on pads",
        "Make a beat drawn with mouse only",
        "Make a beat with a repeating arpeggio",
        "Make a beat with a random arpeggio",
        "Make a beat using chord inversions",
        "Make a beat using only triads",
        "Make a beat using seventh chords",
        "Make a beat with a bass fill every 8 bars",
        "Make a beat with a melody fill every 8 bars",
        "Make a beat with a drum break",
        "Make a beat with a drum solo",
        "Make a beat with a bass solo",
        "Make a beat with a melody solo",
        "Make a beat using only one rhythm pattern",
        "Make a beat using multiple rhythm patterns",
        "Make a beat that loops seamlessly",
        "Make a beat that changes every loop",
        "Make a beat inspired by your favorite song",
        "Make a beat inspired by your least favorite song",
        "Make a beat as fast as possible",
        "Make a beat as slow as possible",
        "Make a beat in exactly 20 minutes"
    ]
    private static var shuffledPrompts: [String] = prompts.shuffled()
    private static var currentIndex = 0
    
    static func nextPrompt() -> String {
        // If we've gone through all prompts, reshuffle
        if currentIndex >= shuffledPrompts.count {
            shuffledPrompts = prompts.shuffled()
            currentIndex = 0
        }
        
        let prompt = shuffledPrompts[currentIndex]
        currentIndex += 1
        return prompt
    }
}

// MARK: - Practice Session Store
@MainActor
class PracticeSessionStore: ObservableObject {
    @Published private(set) var sessions: [PracticeSession] = []
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncError: String?
    
    private let container: NSUbiquitousKeyValueStore
    private let saveKey = "practice_sessions"
    
    init() {
        container = NSUbiquitousKeyValueStore.default
        
        // Set up notification observer for iCloud changes
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(iCloudStoreDidChange),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: container
        )
        
        // Load sessions immediately from local cache (fast)
        loadSessions()
        
        // Sync with iCloud in background (don't block UI)
        Task {
            await MainActor.run {
                container.synchronize()
            }
        }
    }
    
    deinit {
        NotificationCenter.default.removeObserver(self)
    }
    
    func addSession(_ session: PracticeSession) {
        sessions.append(session)
        saveSessions()
    }
    
    func sessions(for date: Date) -> [PracticeSession] {
        sessions.filter { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }
    
    func hasSession(on date: Date) -> Bool {
        !sessions(for: date).isEmpty
    }
    
    func totalDuration(for date: Date) -> Int {
        sessions(for: date).reduce(0) { $0 + $1.duration }
    }
    
    func manualSync() {
        isSyncing = true
        lastSyncError = nil
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            let synced = self.container.synchronize()
            self.isSyncing = false
            
            if !synced {
                self.lastSyncError = "iCloud sync failed. Please check your iCloud settings."
            } else {
                self.loadSessions()
            }
        }
    }
    
    private func saveSessions() {
        // Save to both local and iCloud
        if let encoded = try? JSONEncoder().encode(sessions) {
            // Local backup
            UserDefaults.standard.set(encoded, forKey: saveKey)
            
            // iCloud sync
            container.set(encoded, forKey: saveKey)
            container.synchronize()
        }
    }
    
    private func loadSessions() {
        // Load from local UserDefaults first (fast, synchronous)
        if let localData = UserDefaults.standard.data(forKey: saveKey),
           let decoded = try? JSONDecoder().decode([PracticeSession].self, from: localData) {
            sessions = decoded.sorted { $0.date > $1.date }
        }
        
        // Then check iCloud in background (slower, asynchronous)
        Task {
            if let iCloudData = container.data(forKey: saveKey),
               let decoded = try? JSONDecoder().decode([PracticeSession].self, from: iCloudData) {
                
                await MainActor.run {
                    // Merge with existing sessions (avoid duplicates)
                    let existingIDs = Set(sessions.map { $0.id })
                    let newSessions = decoded.filter { !existingIDs.contains($0.id) }
                    
                    if !newSessions.isEmpty {
                        sessions.append(contentsOf: newSessions)
                        sessions = Array(Dictionary(grouping: sessions, by: { $0.id }).values.compactMap { $0.first })
                            .sorted { $0.date > $1.date }
                        
                        // Update local cache with merged data
                        saveSessions()
                    }
                }
            }
        }
    }
    
    @objc private func iCloudStoreDidChange(_ notification: Notification) {
        DispatchQueue.main.async {
            self.loadSessions()
        }
    }
}

// MARK: - Main App View
struct ContentView: View {
    @StateObject private var sessionStore = PracticeSessionStore()
    @State private var isReady = false
    
    var body: some View {
        Group {
            if isReady {
                MainTabView(sessionStore: sessionStore)
                    .transition(.opacity)
            } else {
                // Splash screen - shown immediately on launch
                ZStack {
                    Brand.background
                        .ignoresSafeArea()
                    
                    VStack(spacing: 20) {
                        Text("FUNKHAUS")
                            .font(.custom("AllRoundGothicW01-Demi", size: 48))
                            .tracking(2)
                            .foregroundStyle(Brand.primary)
                        
                        ProgressView()
                            .tint(Brand.primary)
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: isReady)
        .onAppear {
            // Show splash for a brief moment, then show main content
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                isReady = true
            }
        }
    }
}

// MARK: - Timer State Manager
@MainActor
class TimerStateManager: ObservableObject {
    @Published var isPracticing = false
    @Published var isTimerActive = false
    @Published var sessionEndTime: Date?
    @Published var isPaused = false
    @Published var pausedTimeRemaining: Int = 0
    @Published var initialMinutes: Int = 20
    @Published var currentPrompt: String = ""
    @Published var sessionStartTime: Date = Date()
}

// MARK: - Main Tab View
struct MainTabView: View {
    @ObservedObject var sessionStore: PracticeSessionStore
    @StateObject private var timerState = TimerStateManager()
    @State private var selectedTab = 0
    @State private var learnTabTapCount = 0
    
    var body: some View {
        ZStack {
            TabView(selection: $selectedTab) {
                TimerView(timerState: timerState, sessionStore: sessionStore)
                    .tabItem {
                        Label("Practice", systemImage: "circle.inset.filled")
                    }
                    .tag(0)
                
                EventsView()
                    .tabItem {
                        Label("Events", systemImage: "calendar")
                    }
                    .tag(1)
                
                LearnView(reloadTrigger: $learnTabTapCount)
                    .tabItem {
                        Label("Learn", systemImage: "book.fill")
                    }
                    .tag(2)
                
                ProfileView(sessionStore: sessionStore)
                    .tabItem {
                        Label("Profile", systemImage: "person.fill")
                    }
                    .tag(3)
            }
            .tint(Brand.primary)
            .onAppear {
                // Configure tab bar appearance
                let appearance = UITabBarAppearance()
                appearance.configureWithDefaultBackground()
                UITabBar.appearance().standardAppearance = appearance
                UITabBar.appearance().scrollEdgeAppearance = appearance
            }
        }
        .preferredColorScheme(.light)
        .onChange(of: selectedTab) { oldValue, newValue in
            // If user taps Learn tab while already on it, increment trigger to reload
            if oldValue == 2 && newValue == 2 {
                learnTabTapCount += 1
            }
        }
        .onChange(of: timerState.isTimerActive) { oldValue, newValue in
            // Hide/show tab bar based on timer state
            withAnimation(.easeInOut(duration: 0.3)) {
                if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                   let window = windowScene.windows.first,
                   let tabBarController = window.rootViewController?.children.first(where: { $0 is UITabBarController }) as? UITabBarController {
                    tabBarController.tabBar.isHidden = newValue
                }
            }
        }
    }
}

// MARK: - 1. Timer View (TM Style)
struct TimerView: View {
    @ObservedObject var timerState: TimerStateManager
    @ObservedObject var sessionStore: PracticeSessionStore
    @State private var practiceMinutes = 20
    @State private var currentPrompt = MusicPromptsManager.nextPrompt()
    
    var body: some View {
        ZStack {
            // Start practice view (when not active)
            if !timerState.isTimerActive {
                StartPracticeView(
                    timerState: timerState,
                    practiceMinutes: $practiceMinutes,
                    currentPrompt: $currentPrompt
                )
            }
            
            // Active timer as fullscreen overlay
            if timerState.isTimerActive {
                ActiveTimerView(
                    timerState: timerState,
                    sessionStore: sessionStore
                )
                .transition(.move(edge: .top).combined(with: .opacity))
                .zIndex(1000)
            }
        }
    }
}

// MARK: - Pixel Dissolve Transition Effect
struct PixelDissolveModifier: ViewModifier, Animatable {
    var progress: Double
    
    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }
    
    func body(content: Content) -> some View {
        content
            .opacity(progress)
            .blur(radius: (1 - progress) * 8)
            .scaleEffect(0.95 + (progress * 0.05))
            .brightness((1 - progress) * 0.2)
    }
}

struct StartPracticeView: View {
    @ObservedObject var timerState: TimerStateManager
    @Binding var practiceMinutes: Int
    @Binding var currentPrompt: String
    @State private var dragOffset: CGFloat = 0
    @State private var dragStartY: CGFloat = 0
    @State private var trackTopY: CGFloat = 0
    @State private var isStretching = false
    @State private var railExpansion: CGFloat = 0
    @State private var contentOpacity: Double = 1
    @State private var showingTimePicker = false
    @State private var knobXPosition: CGFloat = 0
    @State private var knobYPosition: CGFloat = 0
    @State private var finalWipeCornerRadius: CGFloat = 30
    @State private var wipeWidthBoost: CGFloat = 0
    @State private var knobScale: CGFloat = 1
    @State private var knobShadowOpacity: Double = 0.10
    @State private var screenFadeOpacity: Double = 0
    @State private var isReleased = false
    @State private var knobStretchHeight: CGFloat = 60
    @State private var orangeDropOffset: CGFloat = 0
    
    // Pre-initialize haptic generators for better responsiveness
    private let successGenerator = UINotificationFeedbackGenerator()
    private let impactGenerator = UIImpactFeedbackGenerator(style: .light)
    
    private let trackHeight: CGFloat = 280
    private let knobHorizontalInset: CGFloat = 8 // knob narrower than track by this inset on each side
    private let knobVerticalInset: CGFloat = 6 // keep uniform radius visible at both ends
    private let knobSize: CGFloat = 60
    private let trackWidth: CGFloat = 64
    private let liquidThreshold: CGFloat = 0.82
    private let maxOvershoot: CGFloat = 28
    
    private var maxDragDistance: CGFloat {
        // The knob should stretch from initial size to full track height
        // So the drag distance is the height growth it needs to achieve
        let maxKnobHeight = trackHeight - (knobVerticalInset * 2)
        return maxKnobHeight - knobSize
    }
    
    private var effectiveMaxDragDistance: CGFloat {
        maxDragDistance + maxOvershoot
    }
    
    private var dragProgress: CGFloat {
        guard maxDragDistance > 0 else { return 0 }
        // Progress based on the user's actual finger position along the track (un-eased)
        let raw = min(max(dragOffset / maxDragDistance, 0), 1)
        return raw
    }
    
    private var easedProgress: CGFloat {
        let p = dragProgress
        return 1 - pow(1 - p, 2.1)
    }
    
    private var knobYOffset: CGFloat {
        // Keep the knob centered in the track
        0
    }
    
    private var knobHeight: CGFloat {
        // Height of the white knob grows from knobSize up to the track height minus vertical insets
        let maxHeight = trackHeight - (knobVerticalInset * 2)
        let growth = max(0, (maxHeight - knobSize))
        // Tie stretch directly to finger position - no easing, stays 1:1 with drag
        return knobSize + growth * dragProgress
    }
    
    private var knobVerticalOffset: CGFloat {
        // Position knob slightly below the very top so both end radii are uniformly visible
        let trackTopY = -trackHeight / 2
        let knobTopY = trackTopY + knobVerticalInset + knobHeight / 2
        return knobTopY
    }
    

    
    private func sliderXPosition(in geometry: GeometryProxy) -> CGFloat {
        geometry.size.width - 60 - trackWidth / 2
    }
    
    private func knobCenterYPosition(in geometry: GeometryProxy) -> CGFloat {
        let screenCenterY = geometry.size.height / 2
        let trackStartY = screenCenterY - trackHeight / 2
        let knobStartY = trackStartY + knobSize / 2
        let clampedOffset = min(dragOffset, effectiveMaxDragDistance)
        return knobStartY + clampedOffset
    }
    
    private func resistedDrag(for translation: CGFloat) -> CGFloat {
        let positiveTranslation = max(0, translation)
        let threshold = maxDragDistance * liquidThreshold
        
        if positiveTranslation <= threshold {
            return positiveTranslation
        }
        
        let extra = positiveTranslation - threshold
        let available = effectiveMaxDragDistance - threshold
        let compressed = available * (1 - exp(-extra / 22))
        return min(threshold + compressed, effectiveMaxDragDistance)
    }
    
    private func updateKnobPosition(from knobGeometry: GeometryProxy) {
        let globalFrame = knobGeometry.frame(in: .global)
        knobXPosition = globalFrame.midX
        knobYPosition = globalFrame.midY
    }
    
    var body: some View {
        GeometryReader { geometry in
            let isIPad = geometry.size.width > 768
            let headerHeight: CGFloat = isIPad ? 200 : 140
            let bottomPadding: CGFloat = isIPad ? 150 : 100
            
            ZStack {
                Brand.background
                    .ignoresSafeArea()
                
                VStack(spacing: 0) {
                    // Header with extended height for iPad
                    ZStack(alignment: .bottom) {
                        Brand.primary
                            .ignoresSafeArea(edges: .top)
                        
                        Text("FUNKHAUS")
                            .font(.custom("AllRoundGothicW01-Demi", size: isIPad ? 64 : 48))
                            .tracking(2)
                            .foregroundStyle(.white)
                            .padding(.bottom, 16)
                    }
                    .frame(height: headerHeight)
                    .opacity(contentOpacity)
                    
                    Spacer()
                    
                    HStack(alignment: .center, spacing: isIPad ? 80 : 40) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(currentPrompt)
                                .font(.custom("NType82-Regular", size: isIPad ? 32 : 30))
                                .fontWeight(.bold)
                                .foregroundStyle(Brand.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .minimumScaleFactor(0.7)
                                .lineLimit(3)
                                .transition(.asymmetric(
                                    insertion: .push(from: .leading),
                                    removal: .push(from: .trailing)
                                ))
                                .id(currentPrompt) // ensures animation on change
                            
                            Button(action: {
                                showingTimePicker = true
                            }) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("\(practiceMinutes) mins")
                                        .font(.custom("NType82-Regular", size: isIPad ? 36 : 25))
                                        .foregroundStyle(Brand.primary)
                                        .underline(true, color: Brand.primary)
                                }
                            }
                            .sheet(isPresented: $showingTimePicker) {
                                TimePickerView(selectedMinutes: $practiceMinutes)
                            }
                            
                            // New "Next Prompt" button as requested
                            Button(action: {
                                withAnimation {
                                    currentPrompt = MusicPromptsManager.nextPrompt()
                                }
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.2.circlepath")
                                        .font(.subheadline)
                                        .foregroundStyle(Brand.primary)
                                    Text("Next Prompt")
                                        .font(.subheadline)
                                        .foregroundStyle(Brand.primary)
                                }
                                .padding(.vertical, 6)
                                .padding(.horizontal, 16)
                                .background(Brand.subtle)
                                .cornerRadius(8)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.leading, isIPad ? 80 : 50)
                        .opacity(contentOpacity)
                        
                        Spacer()
                        
                        ZStack {
                            // Orange track background
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Brand.primary.opacity(0.88),
                                            Brand.primary,
                                            Brand.primary.opacity(0.96)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .frame(width: trackWidth, height: trackHeight)
                            
                            // White stretching knob
                            Capsule()
                                .fill(Color.white)
                                .frame(width: trackWidth - (knobHorizontalInset * 2), height: isReleased ? knobStretchHeight : knobHeight)
                                .offset(y: knobVerticalOffset)
                                // REMOVED: shadow modifier here as per instructions
                                .animation(.interactiveSpring(response: 0.22, dampingFraction: 0.82), value: dragOffset)
                                .zIndex(1000)
                                .background(
                                    GeometryReader { trackGeometry in
                                        Color.clear
                                            .onAppear {
                                                let globalFrame = trackGeometry.frame(in: .global)
                                                trackTopY = globalFrame.minY
                                            }
                                    }
                                )
                                .gesture(
                                    DragGesture(minimumDistance: 0, coordinateSpace: .global)
                                        .onChanged { value in
                                            // Calculate drag distance from where the gesture started
                                            let fingerY = value.location.y
                                            let dragStartY = value.startLocation.y
                                            let dragDistance = max(0, fingerY - dragStartY)
                                            
                                            let resisted = resistedDrag(for: dragDistance)
                                            dragOffset = resisted
                                            
                                            let progress = dragProgress
                                            
                                            knobShadowOpacity = 0.10 + (progress * 0.06)
                                            
                                            // Fade screen to orange as knob fills
                                            screenFadeOpacity = min(1.0, progress * 1.2)
                                            contentOpacity = 1.0 - (progress * 1.2)
                                            
                                            if progress > liquidThreshold {
                                                isStretching = true
                                            } else {
                                                isStretching = false
                                            }
                                        }
                                        .onEnded { _ in
                                            let completed = dragProgress >= 0.985 || dragOffset >= maxDragDistance + (maxOvershoot * 0.55)
                                            
                                            if completed {
                                                // Store timer state
                                                timerState.isPracticing = true
                                                timerState.initialMinutes = practiceMinutes
                                                timerState.currentPrompt = currentPrompt
                                                timerState.sessionStartTime = Date()
                                                timerState.sessionEndTime = Date().addingTimeInterval(TimeInterval(practiceMinutes * 60))
                                                timerState.isPaused = false
                                                
                                                withAnimation(.easeInOut(duration: 0.50)) {
                                                    contentOpacity = 0
                                                    screenFadeOpacity = 1.0
                                                }
                                                
                                                successGenerator.notificationOccurred(.success)
                                                
                                                withAnimation(.spring(response: 0.5, dampingFraction: 0.8)) {
                                                    timerState.isTimerActive = true
                                                }
                                                
                                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.60) {
                                                    dragOffset = 0
                                                    // Removed railExpansion, wipeWidthBoost, finalWipeCornerRadius resets
                                                    contentOpacity = 1
                                                    screenFadeOpacity = 0
                                                    isStretching = false
                                                    knobShadowOpacity = 0.10
                                                }
                                            } else {
                                                withAnimation(.interactiveSpring(response: 0.28, dampingFraction: 0.80)) {
                                                    dragOffset = 0
                                                    // Removed railExpansion, wipeWidthBoost, finalWipeCornerRadius resets
                                                    contentOpacity = 1
                                                    screenFadeOpacity = 0
                                                    isStretching = false
                                                    finalWipeCornerRadius = 30
                                                    knobShadowOpacity = 0.10
                                                }
                                                
                                                impactGenerator.impactOccurred(intensity: 0.8)
                                            }
                                        }
                                )
                        }
                        .zIndex(500)
                        .frame(width: trackWidth, height: trackHeight)
                        .padding(.trailing, isIPad ? 80 : 50)
                        .onAppear {
                            // Prepare haptic generators for immediate response
                            successGenerator.prepare()
                            impactGenerator.prepare()
                        }
                    }
                    .padding(.bottom, bottomPadding)
                    
                    Spacer()
                }
                
                // Removed the expanding orange circle overlay block
                
                // Orange screen fade overlay
                Brand.primary
                    .ignoresSafeArea()
                    .opacity(screenFadeOpacity)
                    .allowsHitTesting(false)
                    .zIndex(-1000)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Time Picker View
struct TimePickerView: View {
    @Binding var selectedMinutes: Int
    @Environment(\.dismiss) var dismiss
    
    let minuteOptions = Array(5...60)
    
    var body: some View {
        NavigationStack {
            VStack {
                Picker("Minutes", selection: $selectedMinutes) {
                    ForEach(minuteOptions, id: \.self) { minute in
                        Text("\(minute) min")
                            .tag(minute)
                    }
                }
                .pickerStyle(.wheel)
                .padding()
            }
            .navigationTitle("Practice Duration")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Video Player Background View
struct VideoPlayerView: UIViewRepresentable {
    let videoName: String
    
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.backgroundColor = .clear
        
        // Get video URL from bundle
        guard let path = Bundle.main.path(forResource: videoName, ofType: "mp4") else {
            print("❌ Video file not found: \(videoName).mp4")
            print("📁 Looking in bundle for: \(videoName)")
            // List all video files in bundle for debugging
            if let bundlePath = Bundle.main.resourcePath {
                print("📦 Bundle path: \(bundlePath)")
                if let files = try? FileManager.default.contentsOfDirectory(atPath: bundlePath) {
                    let videoFiles = files.filter { $0.hasSuffix(".mp4") || $0.hasSuffix(".mov") }
                    print("🎬 Found video files: \(videoFiles)")
                }
            }
            return view
        }
        
        print("✅ Video file found at: \(path)")
        
        let url = URL(fileURLWithPath: path)
        let player = AVPlayer(url: url)
        
        // Mute audio if you want silent background video
        player.isMuted = false // Set to true if you want no sound
        
        let playerLayer = AVPlayerLayer(player: player)
        playerLayer.videoGravity = .resizeAspectFill
        
        // Set initial frame to full screen
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            playerLayer.frame = CGRect(x: 0, y: 0, width: window.bounds.width, height: window.bounds.height)
        } else {
            playerLayer.frame = UIScreen.main.bounds
        }
        
        view.layer.insertSublayer(playerLayer, at: 0)
        
        // Store player in context to control it
        context.coordinator.player = player
        context.coordinator.playerLayer = playerLayer
        
        // Loop video
        NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: player.currentItem,
            queue: .main
        ) { _ in
            player.seek(to: .zero)
            player.play()
        }
        
        // Monitor playback status
        context.coordinator.statusObserver = player.currentItem?.observe(\.status) { item, _ in
            switch item.status {
            case .readyToPlay:
                print("✅ Video ready to play")
                player.play()
            case .failed:
                print("❌ Video failed to load: \(item.error?.localizedDescription ?? "unknown error")")
            case .unknown:
                print("⚠️ Video status unknown")
            @unknown default:
                break
            }
        }
        
        print("▶️ Attempting video playback")
        
        return view
    }
    
    func updateUIView(_ uiView: UIView, context: Context) {
        // Update layer frame to match full screen when view size changes
        DispatchQueue.main.async {
            if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
               let window = windowScene.windows.first {
                context.coordinator.playerLayer?.frame = CGRect(x: 0, y: 0, width: window.bounds.width, height: window.bounds.height)
            } else {
                context.coordinator.playerLayer?.frame = UIScreen.main.bounds
            }
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }
    
    class Coordinator {
        var player: AVPlayer?
        var playerLayer: AVPlayerLayer?
        var statusObserver: NSKeyValueObservation?
        
        deinit {
            statusObserver?.invalidate()
            player?.pause()
            player = nil
        }
    }
    
    static func dismantleUIView(_ uiView: UIView, coordinator: Coordinator) {
        coordinator.statusObserver?.invalidate()
        coordinator.player?.pause()
        coordinator.player = nil
        coordinator.playerLayer?.removeFromSuperlayer()
    }
}

// MARK: - Active Timer View (Fullscreen Timer)
struct ActiveTimerView: View {
    @ObservedObject var timerState: TimerStateManager
    @ObservedObject var sessionStore: PracticeSessionStore
    
    @State private var timeRemaining: Int = 0
    @State private var pulseScale: CGFloat = 1.0
    @State private var showingPauseConfirm = false
    @State private var showingCompletion = false
    @State private var completionQuote = PracticeQuote(text: "", author: "")
    @State private var contentOpacity: Double = 1.0
    @State private var orangeWipeOffset: CGFloat = 0
    
    // Video background setting - set to nil to use orange background
    let videoFileName: String? = "FUNKHAUS_VID-Long02" // Your video file name (without .mp4)
    
    @Environment(\.scenePhase) private var scenePhase
    
    let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
    
    var body: some View {
        ZStack {
            if showingCompletion {
                SessionCompleteView(
                    quote: completionQuote,
                    duration: timerState.initialMinutes,
                    onDismiss: {
                        showingCompletion = false
                        timerState.isPracticing = false
                        timerState.isTimerActive = false
                    }
                )
                .transition(.opacity)
            } else {
                timerView
            }
        }
        .animation(.easeInOut(duration: 0.4), value: showingCompletion)
        .onChange(of: scenePhase) { oldPhase, newPhase in
            if newPhase == .active && !timerState.isPaused {
                // Recalculate time remaining when app becomes active
                updateTimeRemaining()
            }
        }
        .onAppear {
            // Initialize on first appear or restore state
            if timeRemaining == 0 {
                updateTimeRemaining()
                completionQuote = PracticeQuotes.random()
                
                // Start pulse animation if not paused
                if !timerState.isPaused {
                    withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                        pulseScale = 1.15
                    }
                }
            }
        }
    }
    
    private var timerView: some View {
        ZStack {
            // Video background or orange fallback - fill entire screen
            if let videoName = videoFileName {
                VideoPlayerView(videoName: videoName)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .edgesIgnoringSafeArea(.all)
            } else {
                Brand.primary
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .edgesIgnoringSafeArea(.all)
            }
            
            // Dark overlay for better text readability
            Color.black.opacity(0.3)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .edgesIgnoringSafeArea(.all)
            
            // Content
            VStack {
                // X button to end session
                HStack {
                   Spacer()
                    Button(action: {
                        showingPauseConfirm = true
                    }) {
                        Image(systemName: "xmark")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                    }
                    .padding(.top, 60)
                    .padding(.trailing, 40)
                }
                
                Spacer()
                
                // Pulsing timer display
                ZStack {
                    Circle()
                        .stroke(.white.opacity(0.2), lineWidth: 2)
                        .scaleEffect(timerState.isPaused ? 1.0 : pulseScale)
                    
                    VStack(spacing: 8) {
                        Text(timeString(time: timeRemaining))
                            .font(.custom("NType82-Regular", size: 72))
                            .foregroundStyle(.white)
                        Text(timerState.isPaused ? "PAUSED" : timerState.currentPrompt.uppercased())
                            .font(.caption)
                            .tracking(4)
                            .foregroundStyle(.white.opacity(0.7))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .minimumScaleFactor(0.6)
                            .lineLimit(3)
                            .padding(.horizontal, 40)
                    }
                    .padding(20)
                }
                .frame(width: 280, height: 280)
                .onTapGesture {
                    // Tap to pause/resume
                    timerState.isPaused.toggle()
                    
                    if timerState.isPaused {
                        // Store the current time remaining when pausing
                        timerState.pausedTimeRemaining = timeRemaining
                        pulseScale = 1.0
                    } else {
                        // Set new end time based on paused time remaining
                        timerState.sessionEndTime = Date().addingTimeInterval(TimeInterval(timerState.pausedTimeRemaining))
                        withAnimation(.easeInOut(duration: 4).repeatForever(autoreverses: true)) {
                            pulseScale = 1.15
                        }
                    }
                    
                    let generator = UIImpactFeedbackGenerator(style: .medium)
                    generator.impactOccurred()
                }
                
                Spacer()
                
                // Pause/Resume hint
                Text(timerState.isPaused ? "Tap to resume" : "Tap to pause")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.bottom, 40)
            }
            .opacity(contentOpacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .edgesIgnoringSafeArea(.all)
        .alert("End Practice?", isPresented: $showingPauseConfirm) {
            Button("Cancel", role: .cancel) { }
            Button("End Session", role: .destructive) {
                saveSession()
                timerState.isPracticing = false
                timerState.isTimerActive = false
            }
        } message: {
            Text("Are you sure you want to end your practice session?")
        }
        .onReceive(timer) { _ in
            guard timerState.isTimerActive && !timerState.isPaused else { return }
            
            updateTimeRemaining()
            
            // End session when timer reaches 0
            if timeRemaining <= 0 {
                timeRemaining = 0
                saveSession()
                showingCompletion = true
                
                // Haptic feedback for completion
                let generator = UINotificationFeedbackGenerator()
                generator.notificationOccurred(.success)
            }
        }
    }
    
    private func updateTimeRemaining() {
        guard let endTime = timerState.sessionEndTime else { return }
        let now = Date()
        let remaining = endTime.timeIntervalSince(now)
        timeRemaining = max(0, Int(remaining))
    }
    
    private func saveSession() {
        let totalDuration = (timerState.initialMinutes * 60) - timeRemaining
        // Only save sessions that lasted at least 1 minute
        if totalDuration >= 60 {
            let session = PracticeSession(
                date: timerState.sessionStartTime,
                duration: totalDuration,
                prompt: timerState.currentPrompt
            )
            sessionStore.addSession(session)
        }
    }
    
    func timeString(time: Int) -> String {
        let minutes = time / 60
        let seconds = time % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
}

// MARK: - Session Complete View
struct SessionCompleteView: View {
    let quote: PracticeQuote
    let duration: Int
    let onDismiss: () -> Void
    
    var body: some View {
        ZStack {
            Brand.primary
                .ignoresSafeArea()
            
            VStack(spacing: 32) {
                Spacer()
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.white)
                
                VStack(spacing: 16) {
                    Text("Session Complete!")
                        .font(.custom("NType82-Regular", size: 32))
                        .foregroundStyle(.white)
                    
                    Text("\(duration) minutes")
                        .font(.custom("NType82-Regular", size: 24))
                        .foregroundStyle(.white.opacity(0.8))
                }
                
                Text(quote.formatted)
                    .font(.custom("NType82-Regular", size: 18))
                    .foregroundStyle(.white.opacity(0.9))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
                
                Spacer()
                
                Button(action: onDismiss) {
                    Text("Done")
                        .font(.custom("NType82-Regular", size: 20))
                        .foregroundStyle(Brand.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.white)
                        .cornerRadius(12)
                }
                .padding(.horizontal, 40)
                .padding(.bottom, 40)
            }
        }
    }
}

// MARK: - Events View
struct EventsView: View {
    @StateObject private var eventLoader = CalendarEventLoader()
    @State private var hasAppeared = false
    
    var upcomingEvents: [CalendarEvent] {
        eventLoader.events.filter { $0.isUpcoming || $0.isToday }
    }
    
    var pastEvents: [CalendarEvent] {
        eventLoader.events.filter { $0.isPast && !$0.isToday }
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                Brand.background.ignoresSafeArea()
                
                if eventLoader.isLoading {
                    VStack(spacing: 16) {
                        ProgressView().scaleEffect(1.5).tint(Brand.primary)
                        Text("Loading events...").font(.custom("NType82-Regular", size: 16))
                    }
                } else if eventLoader.events.isEmpty {
                    VStack(spacing: 16) {
                        Image(systemName: "calendar").font(.system(size: 48)).foregroundStyle(Brand.primary.opacity(0.5))
                        Text("No events scheduled").font(.custom("NType82-Regular", size: 20))
                    }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            if !upcomingEvents.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Upcoming").font(.custom("NType82-Regular", size: 24)).fontWeight(.bold).padding(.horizontal)
                                    ForEach(upcomingEvents) { event in
                                        EventCard(event: event, isPast: false).padding(.horizontal)
                                    }
                                }
                            }
                            if !pastEvents.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text("Past Events").font(.custom("NType82-Regular", size: 24)).fontWeight(.bold).foregroundStyle(Brand.secondary.opacity(0.6)).padding(.horizontal)
                                    ForEach(pastEvents.prefix(5)) { event in
                                        EventCard(event: event, isPast: true).padding(.horizontal)
                                    }
                                }
                            }
                        }.padding(.vertical)
                    }
                }
            }
            .navigationTitle("Events")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button(action: { Task { await eventLoader.loadEvents() } }) {
                        Image(systemName: "arrow.clockwise").foregroundStyle(Brand.primary)
                    }
                }
            }
            .onAppear {
                // Only load events when user actually visits this tab
                if !hasAppeared {
                    hasAppeared = true
                    Task { await eventLoader.loadEvents() }
                }
            }
        }
    }
}

struct EventCard: View {
    let event: CalendarEvent
    let isPast: Bool
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 4) {
                    Text(event.dayOfWeek.uppercased()).font(.caption2).fontWeight(.semibold).foregroundStyle(isPast ? Brand.secondary.opacity(0.5) : .white)
                    Text(event.dayNumber).font(.custom("NType82-Regular", size: 28)).fontWeight(.bold).foregroundStyle(isPast ? Brand.secondary.opacity(0.5) : .white)
                }
                .frame(width: 60, height: 60)
                .background(isPast ? Brand.subtle : Brand.primary)
                .cornerRadius(12)
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(event.title).font(.custom("NType82-Regular", size: 18)).fontWeight(.semibold).foregroundStyle(isPast ? Brand.secondary.opacity(0.6) : Brand.secondary)
                    HStack(spacing: 4) {
                        Image(systemName: "clock").font(.caption)
                        Text(event.formattedTime).font(.custom("NType82-Regular", size: 14))
                    }.foregroundStyle(Brand.secondary.opacity(0.7))
                    
                    if let location = event.location, !location.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.circle").font(.caption)
                            Text(location).font(.custom("NType82-Regular", size: 14))
                        }.foregroundStyle(Brand.primary)
                    }
                    
                    if let description = event.description, !description.isEmpty, isExpanded {
                        Text(description).font(.custom("NType82-Regular", size: 14)).foregroundStyle(Brand.secondary.opacity(0.6)).padding(.top, 8)
                    }
                }
                Spacer()
                if event.description != nil && !event.description!.isEmpty {
                    Button(action: { withAnimation { isExpanded.toggle() } }) {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down").font(.caption).foregroundStyle(Brand.primary)
                    }
                }
            }.padding()
        }
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
    }
}

// MARK: - Learn View
struct LearnView: View {
    @Binding var reloadTrigger: Int
    @State private var selectedSection: LearnSection = .explore
    
    enum LearnSection: String, CaseIterable {
        case explore = "Explore"
        case learn = "Learn"
        case guidance = "Guidance"
    }
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Section Picker
                Picker("Section", selection: $selectedSection) {
                    ForEach(LearnSection.allCases, id: \.self) { section in
                        Text(section.rawValue).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .padding()
                .background(Brand.background)
                
                // Content
                ScrollView {
                    switch selectedSection {
                    case .explore:
                        ExploreView()
                    case .learn:
                        LearnResourcesView()
                    case .guidance:
                        GuidanceView()
                    }
                }
                .background(Brand.background)
            }
            .navigationTitle("Learn")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

// MARK: - Explore View (Library of Sessions)
struct ExploreView: View {
    let sessions: [LearningSession] = [
        LearningSession(
            title: "Getting Started with Production",
            description: "Essential foundations for beginning your music production journey",
            duration: "45 min",
            category: "Fundamentals"
        ),
        LearningSession(
            title: "Sound Design Basics",
            description: "Learn to craft your own unique sounds from scratch",
            duration: "60 min",
            category: "Sound Design"
        ),
        LearningSession(
            title: "Mixing Fundamentals",
            description: "Core mixing techniques to make your tracks sound professional",
            duration: "75 min",
            category: "Mixing"
        ),
        LearningSession(
            title: "Drum Programming",
            description: "Create compelling rhythms and drum patterns",
            duration: "50 min",
            category: "Production"
        ),
        LearningSession(
            title: "Arrangement & Structure",
            description: "Build engaging song structures that keep listeners hooked",
            duration: "55 min",
            category: "Arrangement"
        )
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Curated Learning Sessions")
                .font(.custom("NType82-Regular", size: 18))
                .foregroundStyle(Brand.secondary.opacity(0.7))
                .padding(.horizontal)
                .padding(.top)
            
            ForEach(sessions) { session in
                SessionCard(session: session)
                    .padding(.horizontal)
            }
        }
        .padding(.bottom)
    }
}

struct LearningSession: Identifiable {
    let id = UUID()
    let title: String
    let description: String
    let duration: String
    let category: String
}

struct SessionCard: View {
    let session: LearningSession
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(session.category.uppercased())
                    .font(.caption2)
                    .fontWeight(.semibold)
                    .foregroundStyle(Brand.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Brand.primary.opacity(0.1))
                    .cornerRadius(4)
                
                Spacer()
                
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.caption)
                    Text(session.duration)
                        .font(.caption)
                }
                .foregroundStyle(Brand.secondary.opacity(0.6))
            }
            
            Text(session.title)
                .font(.custom("NType82-Regular", size: 20))
                .fontWeight(.semibold)
                .foregroundStyle(Brand.secondary)
            
            Text(session.description)
                .font(.custom("NType82-Regular", size: 15))
                .foregroundStyle(Brand.secondary.opacity(0.7))
                .lineLimit(2)
            
            HStack {
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Brand.primary)
            }
        }
        .padding()
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
    }
}

// MARK: - Learn Resources View (Ableton Links)
struct LearnResourcesView: View {
    let resources: [AbletonResource] = [
        AbletonResource(
            title: "Learning Music",
            url: "https://learningmusic.ableton.com",
            description: "Learn the fundamentals of music making — right in your browser. Covers beats, notes, scales, chords, basslines, melodies, and song structure.",
            icon: "music.note"
        ),
        AbletonResource(
            title: "Learning Synths",
            url: "https://learningsynths.ableton.com",
            description: "Get hands-on with synthesis. This interactive website teaches you the basics of using synthesizers and making music, starting with the foundations of sound and progressing to playable instruments.",
            icon: "waveform"
        ),
        AbletonResource(
            title: "Tuning",
            url: "https://tuning.ableton.com",
            description: "An interactive guide to the surprising variety of tuning systems used around the world. Explore how different cultures create music with different sonic building blocks.",
            icon: "tuningfork"
        )
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Free Interactive Learning from Ableton")
                .font(.custom("NType82-Regular", size: 18))
                .foregroundStyle(Brand.secondary.opacity(0.7))
                .padding(.horizontal)
                .padding(.top)
            
            ForEach(resources) { resource in
                ResourceCard(resource: resource)
                    .padding(.horizontal)
            }
        }
        .padding(.bottom)
    }
}

struct AbletonResource: Identifiable {
    let id = UUID()
    let title: String
    let url: String
    let description: String
    let icon: String
}

struct ResourceCard: View {
    let resource: AbletonResource
    @State private var showingWebView = false
    
    var body: some View {
        Button(action: {
            showingWebView = true
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Image(systemName: resource.icon)
                        .font(.title2)
                        .foregroundStyle(Brand.primary)
                        .frame(width: 50, height: 50)
                        .background(Brand.primary.opacity(0.1))
                        .cornerRadius(10)
                    
                    VStack(alignment: .leading, spacing: 4) {
                        Text(resource.title)
                            .font(.custom("NType82-Regular", size: 20))
                            .fontWeight(.semibold)
                            .foregroundStyle(Brand.secondary)
                        
                        Text(resource.url)
                            .font(.caption)
                            .foregroundStyle(Brand.primary)
                    }
                    
                    Spacer()
                    
                    Image(systemName: "arrow.up.right")
                        .font(.caption)
                        .foregroundStyle(Brand.primary)
                }
                
                Text(resource.description)
                    .font(.custom("NType82-Regular", size: 15))
                    .foregroundStyle(Brand.secondary.opacity(0.7))
                    .multilineTextAlignment(.leading)
            }
            .padding()
            .background(Color.white)
            .cornerRadius(12)
            .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $showingWebView) {
            NavigationStack {
                WebView(url: URL(string: resource.url)!)
                    .navigationTitle(resource.title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") {
                                showingWebView = false
                            }
                        }
                    }
            }
        }
    }
}

// MARK: - Guidance View (Making Music by Dennis DeSantis)
struct GuidanceView: View {
    let guidanceTopics: [GuidanceTopic] = [
        GuidanceTopic(
            title: "Getting Started",
            tips: [
                "Begin with what excites you most about making music",
                "Don't wait for perfect conditions or equipment to start creating",
                "Set small, achievable goals for each session",
                "Embrace imperfection — your early work is part of your journey"
            ]
        ),
        GuidanceTopic(
            title: "Creative Block",
            tips: [
                "Change your environment or tools to spark new ideas",
                "Set arbitrary constraints to focus your creativity",
                "Start with something intentionally bad to remove pressure",
                "Take a break — sometimes distance brings clarity"
            ]
        ),
        GuidanceTopic(
            title: "Workflow & Process",
            tips: [
                "Separate creation from editing — don't judge while you're making",
                "Finish things, even if they're not perfect",
                "Keep a library of ideas, sounds, and sketches",
                "Develop routines that help you get into a creative flow"
            ]
        ),
        GuidanceTopic(
            title: "Sound Design",
            tips: [
                "Learn your tools deeply rather than collecting many tools",
                "Start with simple sounds and build complexity gradually",
                "Use reference tracks to understand how sounds work in context",
                "Trust your ears over what looks good on a screen"
            ]
        ),
        GuidanceTopic(
            title: "Arrangement",
            tips: [
                "Study songs you love — map out their structure",
                "Think about energy curves and listener attention spans",
                "Every section should have a purpose",
                "Less is often more — remove what doesn't serve the song"
            ]
        ),
        GuidanceTopic(
            title: "Mixing",
            tips: [
                "Start with levels before reaching for plugins",
                "Mix at low volumes to protect your ears and make better decisions",
                "Reference your mix on different systems",
                "Take breaks — ear fatigue leads to poor decisions"
            ]
        ),
        GuidanceTopic(
            title: "Overcoming Perfectionism",
            tips: [
                "Done is better than perfect",
                "Your 'failures' teach you more than your successes",
                "Set a deadline and stick to it",
                "Remember that no one else hears the version in your head"
            ]
        ),
        GuidanceTopic(
            title: "Finding Your Sound",
            tips: [
                "Your limitations and mistakes are part of your unique voice",
                "Make what you want to hear, not what you think others want",
                "Your influences will naturally blend into something new",
                "Consistency over time reveals your authentic sound"
            ]
        )
    ]
    
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Production Wisdom")
                    .font(.custom("NType82-Regular", size: 18))
                    .foregroundStyle(Brand.secondary.opacity(0.7))
                
                Text("Inspired by Making Music by Dennis DeSantis")
                    .font(.caption)
                    .foregroundStyle(Brand.secondary.opacity(0.5))
                    .italic()
            }
            .padding(.horizontal)
            .padding(.top)
            
            ForEach(guidanceTopics) { topic in
                GuidanceCard(topic: topic)
                    .padding(.horizontal)
            }
        }
        .padding(.bottom)
    }
}

struct GuidanceTopic: Identifiable {
    let id = UUID()
    let title: String
    let tips: [String]
}

struct GuidanceCard: View {
    let topic: GuidanceTopic
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button(action: {
                withAnimation(.spring(response: 0.3)) {
                    isExpanded.toggle()
                }
            }) {
                HStack {
                    Text(topic.title)
                        .font(.custom("NType82-Regular", size: 20))
                        .fontWeight(.semibold)
                        .foregroundStyle(Brand.secondary)
                    
                    Spacer()
                    
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(Brand.primary)
                }
            }
            .buttonStyle(.plain)
            
            if isExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(topic.tips.enumerated()), id: \.offset) { index, tip in
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(Brand.primary)
                                .frame(width: 6, height: 6)
                                .padding(.top, 6)
                            
                            Text(tip)
                                .font(.custom("NType82-Regular", size: 15))
                                .foregroundStyle(Brand.secondary.opacity(0.8))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 4)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding()
        .background(Color.white)
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 8, x: 0, y: 2)
    }
}

// MARK: - WebKit WebView for SwiftUI
struct WebView: UIViewRepresentable {
    let url: URL
    
    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        let request = URLRequest(url: url)
        webView.load(request)
    }
}

// MARK: - Profile View
struct ProfileView: View {
    @ObservedObject var sessionStore: PracticeSessionStore
    @State private var selectedDate = Date()
    @State private var userName: String = ""
    @State private var showingNameEditor = false
    
    var totalMinutes: Int {
        sessionStore.sessions.reduce(0) { $0 + $1.durationMinutes }
    }
    
    var totalSessions: Int {
        sessionStore.sessions.count
    }
    
    var displayName: String {
        if userName.isEmpty {
            return "there"
        }
        return userName
    }
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    // Greeting section
                    HStack {
                        Text("Hello \(displayName)")
                            .font(.custom("NType82-Regular", size: 32))
                            .fontWeight(.bold)
                            .foregroundStyle(Brand.secondary)
                        
                        Spacer()
                        
                        Button(action: {
                            showingNameEditor = true
                        }) {
                            Image(systemName: "pencil.circle.fill")
                                .font(.title2)
                                .foregroundStyle(Brand.primary)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.top)
                    
                    // Stats section
                    VStack(spacing: 16) {
                        HStack(spacing: 20) {
                            StatCard(
                                title: "Total Sessions",
                                value: "\(totalSessions)",
                                icon: "music.note.list"
                            )
                            
                            StatCard(
                                title: "Total Minutes",
                                value: "\(totalMinutes)",
                                icon: "clock.fill"
                            )
                        }
                        .padding(.horizontal)
                    }
                    .padding(.top)
                    
                    // Calendar section
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Practice Calendar")
                            .font(.custom("NType82-Regular", size: 22))
                            .foregroundStyle(Brand.secondary)
                            .padding(.horizontal)
                        
                        DatePicker(
                            "Select Date",
                            selection: $selectedDate,
                            displayedComponents: .date
                        )
                        .datePickerStyle(.graphical)
                        .tint(Brand.primary)
                        .padding(.horizontal)
                        
                        if sessionStore.hasSession(on: selectedDate) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Sessions on \(selectedDate.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.headline)
                                    .foregroundStyle(Brand.secondary)
                                
                                ForEach(sessionStore.sessions(for: selectedDate)) { session in
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Image(systemName: "checkmark.circle.fill")
                                                .foregroundStyle(Brand.primary)
                                            Text(session.formattedDuration)
                                                .font(.custom("NType82-Regular", size: 16))
                                            Spacer()
                                            Text(session.date.formatted(date: .omitted, time: .shortened))
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        
                                        if let prompt = session.prompt {
                                            Text(prompt)
                                                .font(.custom("NType82-Regular", size: 14))
                                                .foregroundStyle(Brand.secondary.opacity(0.7))
                                                .italic()
                                                .padding(.leading, 28)
                                        }
                                    }
                                    .padding()
                                    .background(Color.white)
                                    .cornerRadius(8)
                                }
                            }
                            .padding(.horizontal)
                        }
                    }
                    
                    // Recent sessions
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Recent Sessions")
                            .font(.custom("NType82-Regular", size: 22))
                            .foregroundStyle(Brand.secondary)
                            .padding(.horizontal)
                        
                        if sessionStore.sessions.isEmpty {
                            Text("No practice sessions yet. Start your first session!")
                                .font(.custom("NType82-Regular", size: 16))
                                .foregroundStyle(.secondary)
                                .padding()
                        } else {
                            ForEach(sessionStore.sessions.prefix(10)) { session in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(session.date.formatted(date: .abbreviated, time: .shortened))
                                                .font(.custom("NType82-Regular", size: 16))
                                                .foregroundStyle(Brand.secondary)
                                            Text(session.formattedDuration)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Brand.primary)
                                    }
                                    
                                    if let prompt = session.prompt {
                                        Text(prompt)
                                            .font(.custom("NType82-Regular", size: 14))
                                            .foregroundStyle(Brand.secondary.opacity(0.7))
                                            .italic()
                                    }
                                }
                                .padding()
                                .background(Color.white)
                                .cornerRadius(8)
                            }
                            .padding(.horizontal)
                        }
                    }
                    .padding(.bottom)
                }
            }
            .background(Brand.background)
            .navigationTitle("Profile")
            .sheet(isPresented: $showingNameEditor) {
                NameEditorView(userName: $userName)
            }
            .onAppear {
                loadUserName()
            }
        }
    }
    
    private func loadUserName() {
        if let savedName = UserDefaults.standard.string(forKey: "user_first_name") {
            userName = savedName
        }
    }
}

// MARK: - Name Editor View
struct NameEditorView: View {
    @Binding var userName: String
    @State private var editedName: String = ""
    @Environment(\.dismiss) var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Text("What's your first name?")
                    .font(.custom("NType82-Regular", size: 24))
                    .fontWeight(.semibold)
                    .foregroundStyle(Brand.secondary)
                
                TextField("First name", text: $editedName)
                    .font(.custom("NType82-Regular", size: 20))
                    .padding()
                    .background(Brand.subtle)
                    .cornerRadius(10)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                
                Spacer()
            }
            .padding()
            .background(Brand.background)
            .navigationTitle("Edit Name")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        userName = editedName
                        UserDefaults.standard.set(editedName, forKey: "user_first_name")
                        dismiss()
                    }
                    .disabled(editedName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                editedName = userName
            }
        }
    }
}

// MARK: - Stat Card Component
struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title)
                .foregroundStyle(Brand.primary)
            
            Text(value)
                .font(.custom("NType82-Regular", size: 32))
                .foregroundStyle(Brand.secondary)
            
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color.white)
        .cornerRadius(12)
    }
}
#Preview {
    ContentView()
}
