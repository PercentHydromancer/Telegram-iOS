import Foundation

func groupedDigits(_ value:String)->String {
    var result=""
    for (index,digit) in value.enumerated() {
        if index==3 || index==6 {result.append(" ")}
        result.append(digit)
    }
    return result
}

func displayPhone(_ number:String)->String {
    if number.hasPrefix("+888"),validDwelPhone(number) {return "+888 "+groupedDigits(String(number.dropFirst(4)))}
    guard let code=["+888","+380","+7"].first(where:{number.hasPrefix($0) && number.count==$0.count+8}),
          number.dropFirst().allSatisfy({$0.isNumber}) else{return number}
    return code+" "+groupedDigits(String(number.suffix(8)))
}

func compactPhone(_ text:String)->String {
    text.filter{!$0.isWhitespace && $0 != "-" && $0 != "(" && $0 != ")"}
}

func validDwelPhone(_ number:String)->Bool {
    number.range(of:"^\\+(?:(?:7|380)[0-9]{8}|888[0-9]{3,8})$",options:.regularExpression) != nil
}
