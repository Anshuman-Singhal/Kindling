import XCTest
@testable import KindlingCore
@testable import KindlingSpeech
/// Probe only: lines the rules were not written against, in other voices and at other speeds.
final class HoldoutProbe: XCTestCase {
    func testProbe() async throws {
        let t = Transcriber()
        let lines: [(String, String)] = [
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] delete that last sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] delete that last sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] delete that last sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] delete that last sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] delete that last sentence"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] scratch that last sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] scratch that last sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] scratch that last sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] scratch that last sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] scratch that last sentence"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] delete that [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] delete that [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] delete that [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] delete that [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] delete that"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] erase that last part [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] erase that last part [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] erase that last part [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] erase that last part [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] erase that last part"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] wait scratch that [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] wait scratch that [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] wait scratch that [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] wait scratch that [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] wait scratch that"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] remove last sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] remove last sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] remove last sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] remove last sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] remove last sentence"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] uh delete that last sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] uh delete that last sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] uh delete that last sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] uh delete that last sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] uh delete that last sentence"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] no delete that last part [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] no delete that last part [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] no delete that last part [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] no delete that last part [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] no delete that last part"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] take that last sentence out [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] take that last sentence out [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] take that last sentence out [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] take that last sentence out [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] take that last sentence out"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] get rid of that last part [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] get rid of that last part [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] get rid of that last part [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] get rid of that last part [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] get rid of that last part"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] delete that sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] delete that sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] delete that sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] delete that sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] delete that sentence"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 0]] oh sorry delete that last sentence [[slnc 0]] My flight lands at eight on Sunday"),
            ("command", "We had a good call with the client. They want to launch in the spring [[slnc 120]] oh sorry delete that last sentence [[slnc 80]] They want to launch in the fall"),
            ("command", "Hey Maya, hope your week is going well. The designs are ready for review [[slnc 350]] oh sorry delete that last sentence [[slnc 250]] The designs need one more day"),
            ("command", "I started learning violin again. My teacher is moving to Austin [[slnc 900]] oh sorry delete that last sentence [[slnc 600]] My teacher is staying in Dallas"),
            ("command", "I finished the slides for the offsite. My flight lands at six on Sunday [[slnc 150]] oh sorry delete that last sentence"),
            ("words", "Pack a tent, stove and lantern [[slnc 250]] delete lantern"),
            ("words", "The food was absolutely amazing [[slnc 250]] delete the word absolutely"),
            ("words", "Dinner is at seven with Omer [[slnc 250]] delete with Omer"),
            ("words", "She plays guitar and drums [[slnc 200]] delete that last word"),
            ("words", "We tried soup and salad and pasta [[slnc 200]] delete the last two words"),
            ("words", "I like the red one. I like the green one. I like the blue one [[slnc 250]] delete the last two sentences"),
            ("words", "Dinner is Friday [[slnc 100]] actually Saturday"),
            ("words", "Call me at four no wait five"),
            ("words", "The rent is due in March I mean April"),
            ("words", "See you tomorrow scratch that tonight"),
            ("words", "Book it for Sunday sorry Monday at noon"),
            ("mention", "My boss told me to delete that last part of the deck"),
            ("mention", "If you delete that last sentence the paragraph reads better"),
            ("mention", "You should scratch that itch and start a band"),
            ("mention", "Can you remove that button from the header"),
            ("mention", "Please delete the old branch and push the new one"),
            ("mention", "I had to delete that app because it was slow"),
            ("mention", "Undo that change in the config file and restart the server"),
            ("mention", "The scratch that command is my favorite"),
            ("mention", "She asked if we could remove that last line from the invoice"),
            ("mention", "Open the spreadsheet and delete the last column"),
            ("mention", "It took an hour to get rid of that last bug"),
            ("mention", "We never delete that last backup"),
            ("filler", "Um so I was uh wondering if we could uhh meet later"),
            ("filler", "Ahh okay that makes sense now"),
            ("filler", "The uh main thing is um to keep it simple"),
            ("filler", "We went to um the lake [[slnc 200]] uh [[slnc 200]] on Saturday"),
            ("filler", "Hmm I think uh you're right"),
            ("filler", "Send the uh the invoice to um accounting"),
            ("filler", "Um. Uh. Let's go with the second one"),
            ("filler", "He uh he said no"),
            ("filler", "Can we uh push it to um next Friday"),
            ("filler", "The answer is [[slnc 400]] um [[slnc 400]] forty two"),
            ("filler", "Uhhhh I don't know ummmm maybe"),
            ("ramble", "So I wanted to give you a quick update on the project we finished the login page on Monday and the team is testing it now and I think we can ship it by Friday if nothing breaks and then we can start on the search page"),
            ("ramble", "Hey Sam, thanks for sending the photos, I looked at them last night, they turned out great, I want to print two of them for my mom, can you send me the full size ones"),
            ("ramble", "I went to the store this morning um and they were out of the bread I like so I got the other one and then I ran into Alan and we talked for like an hour about his trip and he said we should all go together next year"),
            ("ramble", "Um okay so the plan for tomorrow is uh we meet at the station at nine [[slnc 300]] delete that last sentence [[slnc 200]] we meet at the hotel at ten and then we drive to the coast and uh we should be back by dinner")
        ]
        let voices = [("Karen", "175"), ("Samantha", "220"), ("Daniel", "160"), ("Moira", "190")]
        for (i, l) in lines.enumerated() {
            for v in l.0 == "command" || l.0 == "ramble" ? [voices[i % 4], voices[(i + 1) % 4]] : voices {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("h.aiff")
                try? FileManager.default.removeItem(at: url)
                let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/say")
                p.arguments = ["-v", v.0, "-r", v.1, "-o", url.path, l.1]
                try p.run(); p.waitUntilExit()
                guard let s = try? Transcriber.loadSamples(from: url), !s.isEmpty else { print("NOAUDIO \(v.0)"); continue }
                let raw = try await t.transcribe(s)
                print("HOLD|\(i)|\(v.0)|\(raw)")
            }
        }
    }
}
