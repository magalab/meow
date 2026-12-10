import Foundation
import Testing
@testable import MeowLauncher

struct CalculatorTests {
    @Test
    func evaluatesOperatorPrecedenceAndParentheses() {
        let calculator = CalculatorEvaluator()

        #expect(calculator.evaluate("1 + 2 * 3") == Decimal(7))
        #expect(calculator.evaluate("(1 + 2) * 3") == Decimal(9))
        #expect(calculator.evaluate("-5.5 * 2") == Decimal(-11))
    }

    @Test
    func evaluatesPercentagesAndRejectsInvalidExpressions() {
        let calculator = CalculatorEvaluator()

        #expect(calculator.evaluate("20%") == Decimal(string: "0.2"))
        #expect(calculator.evaluate("50 * 20%") == Decimal(10))
        #expect(calculator.evaluate("1 / 3") != nil)
        #expect(calculator.evaluate("1 / 0") == nil)
        #expect(calculator.evaluate("(1 + 2") == nil)
        #expect(calculator.evaluate("1 + two") == nil)
        let largeNumber = String(repeating: "9", count: 100)
        #expect(calculator.evaluate("\(largeNumber) * \(largeNumber)") == nil)
    }

    @Test
    func implicitArithmeticQueryRejectsDatesAndRanges() {
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("12 * 34"))
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("100+50"))
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("100 - 20"))
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("20%"))
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("10/2"))
        #expect(CalculatorEvaluator.isImplicitArithmeticQuery("(10-3)*2"))

        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("2024-12-10"))
        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("2024/12/10"))
        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("10-20"))
        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("400-800-1234"))
        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("2026"))
        #expect(!CalculatorEvaluator.isImplicitArithmeticQuery("safari"))
    }
}
