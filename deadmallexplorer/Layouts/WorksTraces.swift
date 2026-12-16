import Foundation

enum PackardTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 1030, context: grid(),
                   zones: [court(), workshops(), north(), south(), boulevard()])
    }

    private static func grid() -> [TraceMark] {
        [.line([(0,816),(219,645),(325,498),(443,235),(550,127),(736,0)]),
         .line([(0,750),(188,610),(295,482),(409,223),(534,99),(673,0)]),
         .line([(418,0),(567,143),(1117,1280)]),
         .line([(0,854),(410,390),(660,865)]),
         .line([(0,1221),(488,970)]),
         .line([(57,1280),(1276,732)]),
         .line([(932,0),(1280,703)]),
         .line([(700,446),(1280,164)]),
         .line([(776,587),(1280,336)]),
         .area([(364,489),(409,397),(555,661),(482,689),(422,558),(397,564)]),
         .area([(315,787),(551,664),(573,715),(342,837)])]
    }

    private static func court() -> TraceZone {
        TraceZone("Courtyard block",
                  "Long walls enclosed a series of smaller yards just north of the boulevard. The site forms a single pale strip in the later image.",
                  at: (721,661), .area([(609,573),(746,509),(862,749),(686,837),(670,794),(716,777)]))
    }

    private static func workshops() -> TraceZone {
        TraceZone("Parallel bays",
                  "The repeated rooflines ran across the narrow site. Compare their spacing with the columns in the earlier factory drawing.",
                  at: (623,470), .area([(524,385),(651,327),(745,509),(607,575)]))
    }

    private static func north() -> TraceZone {
        TraceZone("North end",
                  "A pale roof filled the wedge next to the freeway. It stands out in both frames as much of the darker complex disappears.",
                  at: (538,273), .area([(456,276),(564,171),(643,329),(510,389)]))
    }

    private static func south() -> TraceZone {
        TraceZone("South works",
                  "The factory continued south of the street. Open ground in the later photograph follows the same diagonal as the remaining blocks.",
                  at: (919,1039), .area([(768,856),(883,807),(1098,1277),(958,1277),(821,990),(858,975)]))
    }

    private static func boulevard() -> TraceZone {
        TraceZone("East Grand Boulevard",
                  "Use the broad road to line up the two halves of the plant. Its course survives the loss of the surrounding buildings.",
                  at: (555,921), .area([(343,1002),(1251,569),(1265,594),(356,1035)]))
    }
}

enum DominoTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 1280, meters: 664, context: waterfront(),
                   zones: [refinery(), wharf(), north(), bridge(), inland()])
    }

    private static func waterfront() -> [TraceMark] {
        [.line([(744,0),(686,142),(690,205),(645,207),(419,898),(470,917),(452,990),
                (398,1120),(346,1280)]),
         .line([(515,1280),(864,258),(1058,0)]),
         .line([(843,1280),(1118,341),(1280,105)]),
         .line([(814,410),(1280,564)]),
         .line([(756,589),(1280,756)]),
         .line([(700,752),(1280,937)]),
         .line([(651,889),(1280,1095)]),
         .area([(582,495),(635,345),(689,363),(642,516)]),
         .area([(482,965),(551,719),(679,755),(589,1011)]),
         .area([(849,341),(930,365),(908,429),(830,401)])]
    }

    private static func refinery() -> TraceZone {
        TraceZone("Refinery block",
                  "The brick factory stood midway along the waterfront parcel. The new glass roof is set within that old outline.",
                  at: (626,606), .area([(571,532),(738,582),(694,726),(534,684)]))
    }

    private static func wharf() -> TraceZone {
        TraceZone("Waterfront apron",
                  "A narrow strip of hard surface once ran between the refinery and the East River. The park follows its edge.",
                  at: (477,815), .area([(654,218),(684,233),(473,898),(420,892)]))
    }

    private static func north() -> TraceZone {
        TraceZone("North shed",
                  "The wide roof at the northern end reached almost to the street. New buildings now stop short of the waterfront path.",
                  at: (735,295), .area([(664,211),(840,271),(798,387),(631,336)]))
    }

    private static func bridge() -> TraceZone {
        TraceZone("Williamsburg Bridge",
                  "The bridge marks the south end of the redevelopment. Follow its shadow across the river to locate the old industrial shoreline.",
                  at: (313,977), .area([(18,843),(1194,1267),(1068,1278),(9,892)]))
    }

    private static func inland() -> TraceZone {
        TraceZone("Inland parcel",
                  "Across the avenue, a grassy rectangle once interrupted the grid. A bright roof fills it in the later image.",
                  at: (786,854), .area([(703,773),(885,834),(850,933),(675,872)]))
    }
}

enum TerminalTrace {
    static func study() -> TraceStudy {
        TraceStudy(pixels: 800, meters: 590, context: streets(),
                   zones: [depot(), park(), yard(), annex()])
    }

    private static func streets() -> [TraceMark] {
        [.line([(0,19),(800,19)]),
         .line([(539,0),(740,512),(800,590)]),
         .line([(261,16),(358,268),(418,235),(483,218),(544,42)]),
         .line([(487,0),(419,229),(339,285),(274,381),(253,446)]),
         .line([(516,356),(664,276)]),
         .line([(518,352),(607,545),(733,499)]),
         .line([(165,775),(257,578)]),
         .line([(351,359),(472,397)]),
         .line([(329,390),(455,430)]),
         .line([(0,488),(189,509),(492,590),(645,645),(800,735)]),
         .line([(0,503),(181,526),(492,609),(660,670),(798,748)])]
    }

    private static func depot() -> TraceZone {
        TraceZone("Station building",
                  "The waiting room faced the park, with the concourse behind it. The original street-level plan shows how the rooms connected.",
                  at: (400,399), .area([(354,324),(497,360),(453,477),(418,466),(407,490),(361,475),
                                        (368,450),(299,430),(328,357),(347,362)]))
    }

    private static func park() -> TraceZone {
        TraceZone("Roosevelt Park",
                  "The approaches once divided the park in front of the station. A circle of paths now draws the eye toward the entrance.",
                  at: (430,149), .area([(286,44),(529,41),(639,284),(529,322),(493,260),(443,244),
                                        (414,249),(364,267)]))
    }

    private static func yard() -> TraceZone {
        TraceZone("Passenger platforms",
                  "The long, narrow platforms lined the south side. Compare the rows of concrete with the later open space beside the tracks.",
                  at: (369,536), .area([(208,439),(516,527),(489,603),(182,519)]))
    }

    private static func annex() -> TraceZone {
        TraceZone("East block",
                  "The dark roof beyond the station was separated by a side street. In the later frame the roof and grounds have changed together.",
                  at: (642,468), .area([(573,444),(673,402),(719,497),(615,535)]))
    }
}
