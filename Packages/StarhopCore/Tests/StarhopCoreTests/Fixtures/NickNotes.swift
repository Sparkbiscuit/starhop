/// Nick's four real DJ notes, verbatim from `web/src/lib/fixtures/nick-notes.ts` (the literals were
/// printed from that file by Node, so every space, newline and 🔥 is the web's). The notes parser's tests
/// run on these, as the web's do.
enum NickNotes {
    static let notes: [String] = [
        "Brand new Chanel slayyyter > Wasted tiesto in Gflat🔥🔥🔥\n> ritual tiesto\nritual> saving up 🔥🔥🔥🔥🔥🔥🔥🔥🔥> \n\n\nSay my name/get lucky\n\nI follow rivers\n\nMake you mine Madison beer ",
        "San frandisco> 3am>messy ",
        "Dj and such\nIkkimel\nSki aguu\nSpring -ski aggu\nIsaac German playlist\nVICKY\nMaurice Conrad \nTank >/mix batman theme\nDanza lucky chops vs Danza kuduuro > open hearts\nMessy>judas\nWhat the hell x language (die right now?)\nSpring\nwanderhure\nfkk\nRadw (> joost?)\nOutside -tourist\nGimme love laszewo\nHe’s so gross samxemma\nCops and robbers sammy virji\nKein kokain > pretty fly for a white guy\nIn your eyes > January ",
        "Wayside ninajirachi > dummo loop wavedash\n\nFriends now former hero",
    ]

    /// SHA-256 of the four notes joined by U+0000, as Node computes it from the TypeScript fixture.
    static let webSHA256 = "bece1e31e6e6e2b27bdc1c938587c9c9b5cce8f7e407abe2e7dd5ff628700aa4"
}
