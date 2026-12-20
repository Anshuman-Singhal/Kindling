/// Small rules for how text goes into the app you're typing in.
public enum PasteText {
    /// Adds a space after a finished sentence, so back-to-back dictations
    /// don't run together ("Done.Next" → "Done. Next").
    public static func prepare(_ text: String) -> String {
        guard let last = text.last else { return "" }
        return ".!?:;".contains(last) ? text + " " : text
    }

    /// Put the user's old clipboard back only if nothing else changed it after we pasted.
    public static func shouldRestoreClipboard(changeCountAfterOurWrite ours: Int, changeCountNow now: Int) -> Bool {
        ours == now
    }
}
