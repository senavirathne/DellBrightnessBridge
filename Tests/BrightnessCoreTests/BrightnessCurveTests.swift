import BrightnessCore
import Testing

struct BrightnessCurveTests {
    @Test func linearCurveKeepsThePercentage() {
        #expect(BrightnessCurve.linear.dellBrightness(forMac: 0) == 0)
        #expect(BrightnessCurve.linear.dellBrightness(forMac: 0.5) == 50)
        #expect(BrightnessCurve.linear.dellBrightness(forMac: 1) == 100)
    }

    @Test func roundsToTheNearestPercent() {
        #expect(BrightnessCurve.linear.dellBrightness(forMac: 0.4756) == 48)
    }

    @Test func interpolatesBetweenPoints() throws {
        let curve = try #require(BrightnessCurve(parsing: "0:0,0.5:10,1:100"))
        #expect(curve.dellBrightness(forMac: 0.25) == 5)
        #expect(curve.dellBrightness(forMac: 0.75) == 55)
    }

    @Test func holdsTheEndValuesOutsideTheCurve() throws {
        let curve = try #require(BrightnessCurve(parsing: "0.2:10,0.8:60"))
        #expect(curve.dellBrightness(forMac: 0) == 10)
        #expect(curve.dellBrightness(forMac: 1) == 60)
    }

    @Test func parsesPairsWithSpaces() {
        #expect(BrightnessCurve(parsing: "0:0, 1:100") == .linear)
    }

    @Test(arguments: ["", "0:0", "1:0,0:100", "0:0,0:50", "0:0,1:101", "0:0,1.5:100", "a:b,1:100", "0:0;1:100"])
    func rejectsInvalidCurves(_ text: String) {
        #expect(BrightnessCurve(parsing: text) == nil)
    }

    @Test func describesItselfInCurveSyntax() {
        #expect(BrightnessCurve.linear.description == "0:0,1:100")
    }
}
