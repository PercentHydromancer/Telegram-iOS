import SwiftUI

private struct StarEntry:Decodable,Identifiable {
    let id,amount,created:Int
}

@available(iOS 16.0,*)
struct StarWallet:View {
    let api:DwelAPI
    @State private var history=[StarEntry]()
    @State private var mode=0
    @State private var issue=""
    @State private var stats=false
    @State private var recipient=""
    @State private var amount=""
    @State private var giving=false
    @State private var working=false
    private var balance:Int {history.reduce(0){$0+$1.amount}}
    private var incoming:Int {history.filter{$0.amount>0}.reduce(0){$0+$1.amount}}
    private var rows:[StarEntry]{history.filter{mode==0 || (mode==1 ? $0.amount>0 : $0.amount<0)}}
    private func load() async {
        do {history=try JSONDecoder().decode([StarEntry].self,from:try await api("stars/history",nil))}
        catch {issue=error.localizedDescription}
    }
    private var totals:some View {
        VStack(spacing:12){
            HStack {
                bundledArt("DGOriginalBalanceStar").resizable().frame(width:38,height:38)
                Text(balance.formatted()).font(.system(size:43,weight:.bold)).minimumScaleFactor(0.6).lineLimit(1)
            }
            Text("Ваш баланс").foregroundStyle(.secondary)
            HStack{
                Button {issue="Платежи отключены. Получайте звёзды от друзей или продавайте подарки на маркете."} label:{Label("Пополнить",systemImage:"plus.circle.fill")}
                Button {stats.toggle()} label:{Label("Статистика",systemImage:"chart.bar.fill")}
            }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).font(.subheadline.bold()).controlSize(.large).lineLimit(1).minimumScaleFactor(0.7)
            Button("Подарить звёзды друзьям"){giving=true}
        }.frame(maxWidth:.infinity).padding(.vertical,12).buttonStyle(.borderless)
    }
    private var chart:some View {
        let start=Calendar.current.startOfDay(for:Date())
        let values=(0..<30).reversed().map{index -> Int in
            let date=Calendar.current.date(byAdding:.day,value: -index,to:start)!
            return history.filter{ $0.amount>0 && Calendar.current.isDate(Date(timeIntervalSince1970:Double($0.created)),inSameDayAs:date)}.reduce(0){$0+$1.amount}
        }
        let top=CGFloat(max(1,values.max() ?? 1))
        return VStack(spacing:18){
            Text("Поступления за 30 дней").bold()
            HStack(alignment:.bottom,spacing:3){
                ForEach(0..<30,id:\.self){i in
                    Rectangle().fill(Color.yellow).frame(height:145*CGFloat(values[i])/top)
                }
            }.frame(height:145,alignment:.bottom)
            Divider()
            Text("За всё время · "+incoming.formatted()+" ⭐")
        }.padding(.vertical,12)
    }
    var body:some View {
        List {
            VStack(spacing:10){
                DwelMotion(name:"StarsBuy").frame(width:120,height:120)
                Text("Звёзды DwelGram").font(.title.bold())
                Text("Покупайте подарки и передавайте звёзды друзьям в DwelGram.").multilineTextAlignment(.center)
            }.frame(maxWidth:.infinity).listRowBackground(Color.clear)
            Section {totals}
            if stats {Section {chart}}
            Section {
                Picker("Операции",selection:$mode){
                    Text("Все операции").tag(0)
                    Text("Зачисления").tag(1)
                    Text("Списания").tag(2)
                }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                if rows.isEmpty {Text("Нет операций").foregroundStyle(.secondary)}
                ForEach(rows){item in
                    HStack{
                        VStack(alignment:.leading){
                            Text(item.amount>0 ? "Зачисление":"Списание").bold()
                            Text(Date(timeIntervalSince1970:Double(item.created)).formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text((item.amount>0 ? "+":"")+item.amount.formatted()+" ⭐").foregroundColor(item.amount>0 ? .green:.red)
                    }
                }
            }
        }.task{await load()}.refreshable{await load()}.animation(.easeInOut(duration:0.22),value:stats)
        .disabled(working)
        .alert("Подарить звёзды",isPresented:$giving){
            TextField("Номер DwelGram",text:$recipient)
            TextField("Количество",text:$amount).keyboardType(.numberPad)
            Button("Передать"){
                working=true
                Task { @MainActor in
                    defer {working=false}
                    do {
                        _ = try await api("stars/send",["number":compactPhone(recipient),"amount":amount])
                        amount="";recipient="";await load()
                    } catch {issue=error.localizedDescription}
                }
            }.disabled((Int(amount) ?? 0)<=0 || recipient.isEmpty)
            Button("Отмена",role:.cancel){}
        } message:{Text("Передачу нельзя отменить.")}
        .alert( issue,isPresented:Binding(get:{!issue.isEmpty},set:{if !$0 {issue=""}})){Button("ОК",role:.cancel){}}
    }
}
