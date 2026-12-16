import Foundation

enum RandallTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 1080, context: drives(),
                   zones: [crossing(), northwest(), west(), southeast(), forecourt()])
    }

    private static func drives() -> [TraceMark] {
        [.line([(0,183),(1280,183)]),
         .line([(148,0),(148,693),(116,1076),(75,1280)]),
         .line([(0,882),(313,972),(939,1140),(1280,1244)]),
         .line([(1104,0),(1104,410),(1205,826),(1205,962),(1103,1280)]),
         .area([(221,420),(278,332),(368,272),(708,269),(900,462),(1005,878),(994,976),
                (931,1034),(812,1031),(401,938),(193,708),(190,530)]),
         .area([(690,595),(794,548),(815,624),(727,666)]),
         .area([(558,715),(658,760),(609,863),(513,818)])]
    }

    private static func crossing() -> TraceZone {
        TraceZone("Central crossing",
                  "Several short wings met here. In the later frame, a straight loading yard cuts through the old junction.",
                  at: (583,619), .area([(422,524),(517,436),(606,505),(685,573),(727,666),(650,753),
                                        (550,704),(498,604),(466,584)]))
    }

    private static func northwest() -> TraceZone {
        TraceZone("Northwest anchor",
                  "The dark roof marked one end of the mall’s longest diagonal. The new warehouse extends beyond its western wall.",
                  at: (428,461), .area([(330,484),(350,469),(365,481),(453,385),(513,442),(403,554)]))
    }

    private static func west() -> TraceZone {
        TraceZone("West wing",
                  "A narrow branch projected into the parking lot. Its tip fell close to the west edge of today’s warehouse.",
                  at: (371,657), .area([(346,648),(483,580),(529,662),(405,711),(394,674),(359,678)]))
    }

    private static func southeast() -> TraceZone {
        TraceZone("Southeast wing",
                  "This broad anchor continued the diagonal beyond the crossing. Follow its outline across the newer rectangular development.",
                  at: (800,823), .area([(650,753),(727,666),(758,653),(793,721),(896,826),(865,855),
                                        (911,902),(868,945),(820,900),(795,924),(685,822),(704,808)]))
    }

    private static func forecourt() -> TraceZone {
        TraceZone("North parking apron",
                  "Faint rows of parked cars point toward the northwest anchor. The replacement lots follow a rectangular grid.",
                  at: (591,320), .area([(469,284),(633,283),(641,349),(597,417),(533,442),(461,377),(484,331)]))
    }
}

enum MetroTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 694, context: roads(),
                   zones: [gallery(), north(), east(), southwest(), south()])
    }

    private static func roads() -> [TraceMark] {
        [.line([(367,0),(270,124),(224,260),(202,422),(201,785),(242,942),(330,1080),
                (441,1174),(571,1202),(677,1201),(810,1147),(894,1050),(950,853),
                (975,599),(970,300),(923,156),(813,0)]),
         .line([(86,0),(51,436),(63,787),(108,990),(182,1127),(321,1280)]),
         .line([(1087,0),(1130,384),(1120,751),(1082,947),(1016,1110),(906,1280)]),
         .line([(0,461),(203,461)]), .line([(978,461),(1280,461)]),
         .line([(492,368),(492,569),(654,569),(654,907)]),
         .area([(696,685),(821,685),(841,725),(841,822),(782,822),(782,806),(695,806)])]
    }

    private static func gallery() -> TraceZone {
        TraceZone("Skylit gallery",
                  "A white strip with dark skylights traces two right-angle turns. Bare ground now separates the buildings it linked.",
                  at: (586,552), .area([(391,364),(564,364),(649,445),(623,468),(624,501),(691,566),
                                        (760,608),(760,685),(696,685),(695,806),(729,806),(729,911),
                                        (485,911),(499,814),(499,654),(417,537),(401,525)]))
    }

    private static func north() -> TraceZone {
        TraceZone("Northern block",
                  "This bright roof capped the north end of the shopping spine. Compare the outline with the isolated block in the later view.",
                  at: (490,261), .area([(412,154),(507,154),(507,195),(567,195),(567,363),(412,363)]))
    }

    private static func east() -> TraceZone {
        TraceZone("Diagonal extension",
                  "The eastern end was set at an angle to the gallery. The newer approach from the east crosses the former parking rows.",
                  at: (779,463), .area([(621,469),(729,363),(775,408),(793,410),(848,488),
                                        (740,597),(690,566),(623,502)]))
    }

    private static func southwest() -> TraceZone {
        TraceZone("West corner",
                  "The square wing rotated toward the southwest parking bays. Its outline remains distinct after the central mall disappeared.",
                  at: (389,625), .area([(340,609),(419,534),(526,639),(447,717)]))
    }

    private static func south() -> TraceZone {
        TraceZone("South end",
                  "A rectangular roof ended the long southern arm. A fresh white roof occupies this end of the site in the second image.",
                  at: (651,969), .area([(576,910),(732,910),(732,1026),(576,1026)]))
    }
}

enum NorthlandTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 1120, context: landmarks(),
                   zones: [center(), fork(), east(), south(), parking()])
    }

    private static func landmarks() -> [TraceMark] {
        [.line([(0,568),(206,754),(422,1017),(628,1280)]),
         .line([(0,532),(216,721),(442,995),(660,1280)]),
         .line([(989,0),(1006,1280)]),
         .line([(10,550),(96,344),(289,162),(964,140)]),
         .line([(564,1180),(750,1085),(874,1049),(1280,1036)]),
         .area([(465,601),(585,666),(674,595),(787,625),(727,681),(805,774),(743,786),
                (662,830),(625,777)]),
         .area([(630,775),(690,824),(748,773),(787,823),(735,868),(658,845)]),
         .line([(439,901),(555,708)]),.line([(648,160),(627,258),(570,345)])]
    }

    private static func center() -> TraceZone {
        TraceZone("Hudson’s block",
                  "The former department store sat inside the retail ring. Its square roof is a useful landmark as the surrounding shops disappear.",
                  at: (589,585), .area([(509,582),(594,509),(669,595),(582,667)]))
    }

    private static func fork() -> TraceZone {
        TraceZone("Northwest branches",
                  "Short arms ran out toward the surrounding lots. The later photograph reveals the gap left by the western branch.",
                  at: (472,395), .area([(419,384),(466,344),(512,398),(561,356),(613,406),(546,467),
                                        (590,509),(509,582),(480,606),(434,586),(400,618),(383,591),(505,482)]))
    }

    private static func east() -> TraceZone {
        TraceZone("East wing",
                  "A second pale roof stood near the eastern perimeter. In the newer view, a long dark strip separates the core from cleared land.",
                  at: (815,694), .area([(726,681),(791,625),(880,724),(814,781)]))
    }

    private static func south() -> TraceZone {
        TraceZone("Southern annex",
                  "This end turned away from the rest of the mall’s diagonal grid. A much broader building occupies the southern parcel today.",
                  at: (672,925), .area([(630,838),(749,871),(693,1007),(595,981)]))
    }

    private static func parking() -> TraceZone {
        TraceZone("Fan of parking bays",
                  "Rows of spaces angled toward the shops. Switch years to see how completely the northeast lot was cleared.",
                  at: (783,362), .area([(668,183),(793,243),(871,318),(879,495),(765,580),(578,351)]))
    }
}
