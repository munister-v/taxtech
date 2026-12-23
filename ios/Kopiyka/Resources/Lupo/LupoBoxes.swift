import SwiftUI

/// Місце кожного шару Лупо в його квадратному кадрі, у частках. Файл пише web/scripts/lupo/pack.py.
enum LupoBox {
    static let tail = CGRect(x: 0.4869, y: 0.37262, width: 0.5131, height: 0.57976)
    static let body = CGRect(x: 0.12857, y: 0.54583, width: 0.58631, height: 0.4244)
    static let head = CGRect(x: 0.18869, y: 0.06131, width: 0.6006, height: 0.59702)
    static let arm = CGRect(x: 0.0875, y: 0.45, width: 0.20833, height: 0.37024)
    static let coin = CGRect(x: 0.1994, y: 0.54583, width: 0.54524, height: 0.45119)
    static let cover = CGRect(x: 0.1506, y: 0.29762, width: 0.61429, height: 0.63036)
    static let eyes = CGRect(x: 0.25714, y: 0.32679, width: 0.37857, height: 0.20119)
    static let grin = CGRect(x: 0.27262, y: 0.48155, width: 0.39107, height: 0.25536)
    static let tailPivot = UnitPoint(x: 0.16, y: 0.845)
    static let armPivot = UnitPoint(x: 0.64, y: 0.743)
    static let headPivot = UnitPoint(x: 0.475, y: 0.61)
}
