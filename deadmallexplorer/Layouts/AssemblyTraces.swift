import Foundation

enum KingsTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 800, meters: 382, context: blocks(),
                   zones: [auditorium(), frontage(), rear(), north()])
    }

    private static func blocks() -> [TraceMark] {
        [.line([(273,0),(300,800)]),.line([(29,0),(131,800)]),
         .line([(0,414),(279,290),(800,261)]),
         .line([(0,662),(287,606)]),
         .line([(286,568),(514,550)]),
         .line([(297,742),(800,708)]),
         .line([(502,279),(541,800)]),
         .line([(687,0),(708,278),(796,493)]),
         .area([(300,314),(424,295),(425,331),(365,364),(355,399),(304,406)]),
         .area([(394,488),(454,482),(457,543),(397,548)]),
         .line([(382,383),(435,448)])]
    }

    private static func auditorium() -> TraceZone {
        TraceZone("Auditorium",
                  "The hall turns diagonally toward the stage at the northeast corner. A new light roof makes its fan shape much easier to see.",
                  at: (447,393), .area([(363,396),(398,359),(454,331),(495,366),
                                        (479,420),(451,471),(388,477),(351,444)]))
    }

    private static func frontage() -> TraceZone {
        TraceZone("Flatbush frontage",
                  "The slender entrance faces the avenue. Its pair of lobbies connected the narrow street front to the much wider auditorium.",
                  at: (309,425), .area([(303,406),(365,399),(353,441),(304,445)]))
    }

    private static func rear() -> TraceZone {
        TraceZone("East parking block",
                  "A wide parking lot bordered the theater. Switch years to spot the new roof and rows of dark panels beyond the auditorium.",
                  at: (622,464), .area([(516,302),(704,288),(768,501),(642,552),(704,683),(551,695)]))
    }

    private static func north() -> TraceZone {
        TraceZone("Northern lot",
                  "The long rectangle across the street serves as a fixed reference for comparing the changes around the hall.",
                  at: (492,170), .area([(360,96),(603,92),(607,249),(365,254)]))
    }
}

enum MichiganTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 800, meters: 420, context: grid(),
                   zones: [theater(), neighboringBlock(), corner(), south()])
    }

    private static func grid() -> [TraceMark] {
        [.line([(0,199),(348,5)]),
         .line([(0,373),(611,36),(662,115),(723,141),(800,158)]),
         .line([(236,0),(398,276),(592,394),(800,398)]),
         .line([(0,283),(261,422),(615,612)]),
         .line([(264,424),(406,279)]),
         .line([(610,145),(344,621)]),
         .line([(393,800),(592,431)]),
         .line([(62,0),(206,399)]),
         .line([(0,810),(351,647)]),
         .line([(441,323),(397,441)]),
         .area([(412,233),(501,195),(519,233),(482,271),(446,276)]),
         .area([(526,380),(604,414),(558,505),(482,461)])]
    }

    private static func theater() -> TraceZone {
        TraceZone("Theater and offices",
                  "The auditorium shares its block with a narrow office wing. The roof gives little hint of the parking decks inside.",
                  at: (395,386), .area([(321,395),(407,308),(493,349),(436,456)]))
    }

    private static func neighboringBlock() -> TraceZone {
        TraceZone("Western lot",
                  "Compare the rows of parking bays with the later building and its shadow across the street from the theater.",
                  at: (282,257), .area([(235,250),(333,201),(381,277),(289,359)]))
    }

    private static func corner() -> TraceZone {
        TraceZone("Eastern corner",
                  "The triangular block stood nearly empty in the older view. A new structure now follows the curved edge near the park.",
                  at: (659,272), .area([(577,339),(671,165),(731,181),(727,378),(603,380)]))
    }

    private static func south() -> TraceZone {
        TraceZone("Southwest parking",
                  "The older image shows spaces packed around a dark roof. A larger building fills the corner in the later view.",
                  at: (162,548), .area([(55,538),(218,475),(278,551),(177,611),(194,671),(134,698)]))
    }
}

enum HoustonTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 845, context: grounds(),
                   zones: [dome(), stadium(), hall(), apron(), south()])
    }

    private static func grounds() -> [TraceMark] {
        let spokes = stride(from: 0, to: 12, by: 1).map { index -> TraceMark in
            let angle = CGFloat(index) * .pi / 6
            return .line([(650,660),(650 + 128 * cos(angle),660 + 128 * sin(angle))])
        }
        return spokes + [
            .oval(x: 523, y: 534, width: 256, height: 252),
            .oval(x: 415, y: 421, width: 476, height: 478),
            .line([(0,942),(597,942),(717,924),(850,843)]),
            .line([(0,206),(150,213),(402,395),(1280,395)]),
            .line([(893,658),(1280,658)]),
            .line([(412,0),(412,1280)]),
            .line([(837,850),(1127,1145)]),
            .line([(0,1143),(777,1143)]),
            .area([(770,1280),(865,1110),(946,1156),(995,1039),(1116,1150),(1041,1280)])]
    }

    private static func dome() -> TraceZone {
        TraceZone("Astrodome",
                  "The circular roof spans the entire seating bowl and playing field. Its spoke pattern is especially clear in the second view.",
                  at: (652,661), .oval(x: 485, y: 496, width: 333, height: 330))
    }

    private static func stadium() -> TraceZone {
        TraceZone("Adjacent stadium",
                  "The newer stadium stands immediately west of the dome. Its straight roof panels contrast with the older radial structure.",
                  at: (206,639), .area([(108,357),(291,357),(295,482),(362,535),(388,640),(363,767),
                                        (309,838),(307,920),(101,927),(100,851),(38,735),(30,610),(108,466)]))
    }

    private static func hall() -> TraceZone {
        TraceZone("Exhibition hall",
                  "The broad rectangular roof beyond the north plaza is a steady reference point across the two aerial views.",
                  at: (857,193), .area([(495,42),(1207,42),(1213,328),(1012,350),(837,327),
                                        (790,375),(652,345),(496,351)]))
    }

    private static func apron() -> TraceZone {
        TraceZone("East apron",
                  "The dark pavement east of the dome makes the ring of trees stand out. The same area appears much lighter in the later frame.",
                  at: (973,587), .area([(849,437),(1102,438),(1101,644),(943,644),(914,540)]))
    }

    private static func south() -> TraceZone {
        TraceZone("South parking rows",
                  "Follow the long line of trees south of the bowl. The wide parking apron separates the dome from the main cross street.",
                  at: (561,1044), .area([(186,974),(659,957),(798,924),(845,1013),(775,1123),(184,1128)]))
    }
}
