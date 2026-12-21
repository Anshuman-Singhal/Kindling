import Foundation

/// Everyday English words. Screen Words never changes these in what you said,
/// and doesn't treat them as names when they're capitalized on screen.
/// The app adds the Mac's own dictionary on top of this list.
public enum CommonWords {
    public static func contains(_ word: String) -> Bool { words.contains(word.lowercased()) }

    static let words: Set<String> = Set("""
    a about above across act add after again against age ago agree agreed ahead air all almost alone along already also although always am among an and another answer any anyone anything anyway app apps are area around as ask asked at away
    back bad be because become been before began begin behind being believe below best better between big bit body book both box boy break bring brought build built business but buy by
    call called came can cannot car care carry case cause change check child children city class clear close code come comes coming common company complete could country course cover create cut
    day days dear deal decide did different do does doing done door down draft draw during
    each early easy eat either else email end enough even evening ever every everyone everything example eye eyes
    face fact fail family far fast feel feet few field file files find fine finish fire first fix follow food for form forward found free friday friend from front full fun further future
    game gave get gets getting give given go goes going gone good got great group grow guess
    had half hand happen happy hard has have he head hear heard help her here hers high him his hit hold home hope hour hours house how however huge
    i idea if important in include into is issue it its itself
    job join just keep kind knew know known
    large last late later learn least leave left less let letter life light like line list little live long look looking lot love low
    made main make making man many march mark may maybe me mean meet meeting member message might mind minute minutes miss moment monday money month more morning most move much must my myself
    name near need needs never new news next nice night no none nor not note nothing now number
    of off offer office often oh ok okay old on once one only open or order other others our out over own
    page paper part pass past people per perhaps person pick place plan play please plus point possible post power prefs present pretty probably problem process product program project pull push put
    question quick quickly quite
    rather read ready real really reason red remember reply report rest result review right road room run running
    said same saturday save saw say says school see seem seen send sent set setup several shall she short should show side simple since small so some someone something sometimes soon sorry sound start started state still stop story such sunday sure system
    table take talk team tell test text than thank thanks that the their them then there these they thing things think this those though thought three through thursday time to today together told tomorrow too took top toward try trying tuesday turn two type
    under understand until up update upon us use used user users using usual
    very view wait want wanted was watch water way we wednesday week weekend well went were what when where whether which while who whole why will with within without word words work working world would write wrong
    yeah year years yes yesterday yet you your yours
    """.split(whereSeparator: { $0.isWhitespace }).map(String.init))
}
