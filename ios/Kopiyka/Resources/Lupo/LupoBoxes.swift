import SwiftUI

/// Місце кожного шару Лупо в його квадратному кадрі, у частках. Файл пише web/scripts/lupo/pack.py.
enum LupoBox {
    static let tail = CGRect(x: 0.4814, y: 0.39435, width: 0.49851, height: 0.52679)
    static let body = CGRect(x: 0.14807, y: 0.56994, width: 0.5625, height: 0.43006)
    static let head = CGRect(x: 0.19643, y: 0.06845, width: 0.56473, height: 0.6183)
    static let arm = CGRect(x: 0.09449, y: 0.45164, width: 0.19494, height: 0.36905)
    static let coin = CGRect(x: 0.20387, y: 0.56994, width: 0.54092, height: 0.43006)
    static let cover = CGRect(x: 0.17857, y: 0.30729, width: 0.58482, height: 0.6064)
    static let eyes = CGRect(x: 0.26116, y: 0.31324, width: 0.38021, height: 0.19568)
    static let grin = CGRect(x: 0.27753, y: 0.45759, width: 0.39062, height: 0.26786)
    static let tailPivot = UnitPoint(x: 0.175, y: 0.889)
    static let armPivot = UnitPoint(x: 0.648, y: 0.741)
    static let headPivot = UnitPoint(x: 0.475, y: 0.61)
}
