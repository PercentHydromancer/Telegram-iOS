import SwiftUI

// Adapted from TelegramUI/Components/Settings/BirthdayPickerScreen/BirthdayPickerComponent.
struct BirthValue {
    var day:Int32 = 1
    var month:Int32 = 1
    var year:Int32?
    init(_ raw:String) {
        let parts=raw.split(separator:"-").compactMap{Int32($0)}
        guard parts.count==2 || parts.count==3 else{return}
        day=parts.last!
        month=parts[parts.count-2]
        if parts.count==3 {year=parts[0]}
    }
    var raw:String { (year.map{String($0)} ?? "-")+String(format:"-%02d-%02d",month,day) }
    var display:String {
        let short=["янв","фев","мар","апр","мая","июн","июл","авг","сен","окт","ноя","дек"]
        guard (1...12).contains(month) else{return ""}
        return String(day)+" "+short[Int(month)-1]+(year.map{" "+String($0)} ?? "")
    }
}
struct BirthdayWheel:UIViewRepresentable {
    @Binding var raw:String
    func makeCoordinator()->Coordinator {Coordinator($raw)}
    func makeUIView(context:Context)->UIPickerView {
        let picker=UIPickerView()
        picker.delegate=context.coordinator
        picker.dataSource=context.coordinator
        context.coordinator.apply(picker)
        return picker
    }
    func updateUIView(_ picker:UIPickerView,context:Context) {
        let c=context.coordinator
        c.raw=$raw
        if c.value.raw != raw {c.value=BirthValue(raw);c.apply(picker)}
    }
    final class Coordinator:NSObject,UIPickerViewDataSource,UIPickerViewDelegate {
        var raw:Binding<String>
        var value:BirthValue
        init(_ raw:Binding<String>) {
            self.raw=raw
            self.value=BirthValue(raw.wrappedValue)
            super.init()
        }
        func apply(_ picker:UIPickerView) {
            picker.reloadAllComponents()
            picker.selectRow(Int((value.year ?? (maxYear+1))-minYear),inComponent:2,animated:false)
            picker.selectRow(Int(value.month)-1,inComponent:1,animated:false)
            picker.selectRow(Int(value.day)-1,inComponent:0,animated:false)
        }
        enum PickerComponent: Int {
            case day = 0
            case month = 1
            case year = 2
        }

        private let calendar = Calendar(identifier: .gregorian)
        private let minYear:Int32 = 1900
        private let maxYear=Int32(Calendar(identifier:.gregorian).component(.year,from:Date()))
        public func numberOfComponents(in pickerView: UIPickerView) -> Int {
            return 3
        }

        public func pickerView(_ pickerView: UIPickerView, numberOfRowsInComponent component: Int) -> Int {
            switch component {
            case PickerComponent.day.rawValue:
                let year = self.value.year ?? 2024
                let month = self.value.month
                let range = calendar.range(of: .day, in: .month, for: calendar.date(from: DateComponents(year: Int(year), month: Int(month)))!)!
                var maxDay = range.upperBound
                if let year = self.value.year, year == self.maxYear {
                    let dateComponents = self.calendar.dateComponents(Set([.month, .day]), from: Date())
                    if dateComponents.month == Int(month), let currentDay = dateComponents.day {
                        maxDay = currentDay + 1
                    }
                }
                return maxDay - range.lowerBound
            case PickerComponent.month.rawValue:
                var maxMonth = 12
                if let year = self.value.year, year == self.maxYear {
                    maxMonth = self.calendar.component(.month, from: Date())
                }
                return maxMonth
            case PickerComponent.year.rawValue:
                return Int(self.maxYear - self.minYear + 2)
            default:
                return 0
            }
        }

        func pickerView(_ picker:UIPickerView,titleForRow row:Int,forComponent component:Int)->String? {
            if component==1 {return ["января","февраля","марта","апреля","мая","июня","июля","августа","сентября","октября","ноября","декабря"][row]}
            if component==2 {return row==Int(maxYear-minYear+1) ? "⎯" : String(Int(minYear)+row)}
            return String(row+1)
        }
        func pickerView(_ picker:UIPickerView,didSelectRow row:Int,inComponent component:Int) {
            switch component {
            case 0:value.day=Int32(row+1)
            case 1:value.month=Int32(row+1)
            default:value.year=row>Int(maxYear-minYear) ? nil : minYear+Int32(row)
            }
            if component != 0 {
                for col in [1,0] {
                    let count=Int32(pickerView(picker,numberOfRowsInComponent:col))
                    if col==1 {value.month=min(count,value.month)} else {value.day=min(count,value.day)}
                    picker.reloadComponent(col)
                    picker.selectRow(Int(col==1 ? value.month : value.day)-1,inComponent:col,animated:false)
                }
            }
            raw.wrappedValue=value.raw
        }
        public func pickerView(_ pickerView: UIPickerView, widthForComponent component: Int) -> CGFloat {
            switch component {
            case PickerComponent.day.rawValue:
                return 50.0
            case PickerComponent.month.rawValue:
                return 145.0
            case PickerComponent.year.rawValue:
                return 75.0
            default:
                return 0
            }
        }

        public func pickerView(_ pickerView: UIPickerView, rowHeightForComponent component: Int) -> CGFloat {
            return 40.0
        }
    }
}

@available(iOS 16.0,*)
struct PrivacyCaption:View {
    let title:String
    @Binding var visibility:String
    var body:some View {
        HStack(spacing:4) {
            Text(title+(visibility=="all" ? " всем." : " только Вам."))
            Menu {
                Picker(title,selection:$visibility) {
                    Text("Все").tag("all")
                    Text("Только я").tag("nobody")
                }
            } label:{Text("Изменить ›").foregroundColor(.accentColor)}
        }
    }
}

@available(iOS 16.0,*)
struct BirthdaySection:View {
    @Binding var date:String
    @Binding var visibility:String
    @State private var expanded=false
    var body:some View {
        DGCard {
            Button {
                UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil)
                withAnimation(.easeInOut(duration:0.2)) {
                    if date.isEmpty {date="--01-01"}
                    expanded.toggle()
                }
            } label:{
                HStack {
                    MenuTitle("День рождения","Cake").foregroundColor(.primary)
                    Spacer()
                    Text(date.isEmpty ? "Добавить" : BirthValue(date).display)
                        .foregroundColor(expanded || date.isEmpty ? .accentColor : .secondary)
                }.padding(.horizontal,16).frame(minHeight:52).contentShape(Rectangle())
            }.buttonStyle(.plain)
            if expanded {
                BirthdayWheel(raw:$date).frame(height:226).listRowInsets(EdgeInsets())
                Button("Удалить день рождения",role:.destructive) {
                    withAnimation {expanded=false;date=""}
                }.padding(.bottom,16)
            }
        }
        PrivacyCaption(title:"Ваш день рождения виден",visibility:$visibility).dgFooter()
        .onAppear {
            #if targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-DwelSamplebirthday") {expanded=true}
            #endif
        }
    }
}
