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
    @State private var topUp=false
    @AppStorage("dwelMotion") private var motion=true
    @Environment(\.accessibilityReduceMotion) private var reduce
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
    @Environment(\.dismiss) private var dismiss
    private func action(_ text:String,_ icon:String,_ run:@escaping ()->Void)->some View {
        Button(action:run) {
            HStack(spacing:6){
                Image(systemName:icon)
                Text(text)
            }.foregroundColor(.white).font(.system(size:17,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth:.infinity,minHeight:52).background(DGLayout.blue,in:Capsule())
            .shadow(color:Color.black.opacity(0.11),radius:12,y:4)
        }.buttonStyle(DGPressStyle())
    }
    private var totals:some View {
        DGCard {
            HStack(spacing:8) {
                bundledArt("DGOriginalBalanceStar").resizable().frame(width:38,height:38)
                Text(balance.formatted()).font(.system(size:48,weight:.bold)).minimumScaleFactor(0.6).lineLimit(1)
            }.padding(.top,16)
            Text("Ваш баланс").foregroundStyle(.secondary).padding(.top,4).padding(.bottom,17)
            HStack(spacing:10){
                action("Пополнить","plus.circle.fill"){topUp=true}
                action("Статистика","chart.bar.fill"){stats.toggle()}
            }.padding(.horizontal,16)
            Button {giving=true} label:{
                Label("Подарить звёзды друзьям",systemImage:"person.2").frame(minHeight:60)
            }
        }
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
        DGPage(title:"Звёзды DwelGram"){
            HStack{GlassControl(system:"chevron.left",label:"Назад"){dismiss()};Spacer()}
        } content:{
            StarScene(avatarOnly:false).frame(maxWidth:414).frame(height:220).padding(.horizontal,-16).padding(.top,-42).padding(.bottom,-37)
            Text("Звёзды DwelGram").font(.system(size:28,weight:.bold)).padding(.bottom,16)
            Text("Покупайте подарки и передавайте звёзды друзьям в DwelGram.").font(.system(size:15)).multilineTextAlignment(.center).padding(.horizontal,26).padding(.bottom,30)
            totals
            if stats {
                DGCard {chart.padding(16)}.padding(.top,22).transition(.opacity.combined(with:.move(edge:.top)))
            }
            DGCard {
                NavigationLink {Market(api:api)} label:{
                    HStack(spacing:16){
                        MenuGlyph(name:"Gift")
                        VStack(alignment:.leading,spacing:4){
                            Text("Маркет подарков").font(.headline)
                            Text("Получайте звёзды за свои коллекционные подарки.").foregroundStyle(.secondary).font(.subheadline)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").foregroundStyle(.tertiary)
                    }.padding(16)
                }.buttonStyle(.plain)
            }.padding(.top,28)
            DGChoice(titles:["Все операции","Зачисления","Списания"],index:$mode).padding(.vertical,17)
            DGCard {
                if rows.isEmpty {Text("Нет операций").foregroundStyle(.secondary).padding(20)}
                ForEach(rows){item in
                    HStack(spacing:12){
                        MenuGlyph(name:"Stars")
                        VStack(alignment:.leading){
                            Text(item.amount>0 ? "Зачисление":"Списание").bold()
                            Text(Date(timeIntervalSince1970:Double(item.created)).formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text((item.amount>0 ? "+":"")+item.amount.formatted()).foregroundColor(item.amount>0 ? .green:.red)
                        bundledArt("DGOriginalBalanceStar").resizable().frame(width:16,height:16)
                    }.padding(16)
                    if item.id != rows.last?.id {Divider().padding(.leading,60)}
                }
            }
        }.task{await load()}.refreshable{await load()}.animation(reduce || !motion ? nil:.easeInOut(duration:0.22),value:stats)
        .sheet(isPresented:$topUp){
            NavigationStack {
                VStack(spacing:20) {
                    DGSheetHeader(title:"Пополнить баланс")
                    StarScene(avatarOnly:false).frame(height:170).allowsHitTesting(false)
                    Text("Звёзды DwelGram").font(.system(size:28,weight:.bold))
                    Text("Получайте звёзды от друзей или продавайте коллекционные подарки на маркете. Оплата реальными деньгами отключена.")
                        .multilineTextAlignment(.center).padding(.horizontal,24)
                    NavigationLink {Market(api:api)} label:{Text("Открыть маркет")}
                        .buttonStyle(DGPrimary()).padding(.horizontal,24)
                    Spacer(minLength:0)
                }.padding(.top,12).background(DGLayout.gray).toolbar(.hidden,for:.navigationBar)
            }.presentationDetents([.height(514),.large])
        }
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
