import Foundation

/// The arithmetic puzzle that has to be solved before an alarm stops.
public struct MathChallenge: Equatable, Sendable {
    public struct Problem: Equatable, Sendable {
        public let text: String
        public let answer: Int
        
        static func random(_ difficulty: MathDifficulty) -> Problem {
            switch difficulty {
            case .easy:
                let a = Int.random(in: 12...49), b = Int.random(in: 11...39)
                return Problem(text: "\(a) + \(b)", answer: a + b)
            case .hard:
                let a = Int.random(in: 13...29), b = Int.random(in: 7...19), c = Int.random(in: 11...99)
                return Problem(text: "\(a) × \(b) + \(c)", answer: a * b + c)
            }
        }
    }
    
    public enum Outcome: Equatable, Sendable { case ignored, wrong, next, solved }
    
    public let required: Int
    public let difficulty: MathDifficulty
    public private(set) var solved = 0
    public private(set) var problem: Problem
    
    public init(required: Int, difficulty: MathDifficulty) {
        self.required = max(1, required)
        self.difficulty = difficulty
        self.problem = .random(difficulty)
    }
    
    /// A wrong answer restarts the streak with a fresh problem, so guessing never pays off.
    public mutating func submit(_ text: String) -> Outcome {
        guard let value = Int(text.trimmingCharacters(in: .whitespaces)) else { return .ignored }
        guard value == problem.answer else {
            solved = 0
            problem = .random(difficulty)
            return .wrong
        }
        solved += 1
        if solved >= required { return .solved }
        problem = .random(difficulty)
        return .next
    }
}
