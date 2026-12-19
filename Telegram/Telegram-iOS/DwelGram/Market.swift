import SwiftUI

struct Sale:Decodable,Identifiable {
    let serial,price:Int
    let name,variant,seller,ref:String
    let mine:Bool
    var id:String {ref}
}

@available(iOS 16.0,*)
struct Market:View {
    let api:DwelAPI
    @State private var sales:[Sale]?
    @State private var selected:Sale?
    @State private var issue=""
    @State private var busy=false
    @State private var search=""
    private let icons=["❤️","🌹","🧸","💐","💍","💎","🏆","🚀","🎂","🎁","🍾","⭐"]
    let catalog=["Сердце","Роза","Мишка","Букет","Кольцо","Бриллиант","Кубок","Ракета","Торт","Подарок","Шампанское","Звезда"]
    func refresh() async {
        do {
            sales=try JSONDecoder().decode([Sale].self,from:try await api("market",nil))
            issue=""
        } catch {issue=error.localizedDescription}
    }
    func order(_ sale:Sale) {
        busy=true
        Task { @MainActor in
            defer {busy=false}
            do {
                if sale.mine {_ = try await api("market/list",["serial":String(sale.serial),"price":"0"])}
                else {_ = try await api("market/buy",["ref":sale.ref])}
                await refresh()
                issue=sale.mine ? "Снято с продажи":"Подарок добавлен в коллекцию"
            } catch {issue=error.localizedDescription}
        }
    }
    var visibleSales:[Sale] {
        (sales ?? []).filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.seller.localizedCaseInsensitiveContains(search)}
    }
    private func offer(_ sale:Sale)->some View {
        Button {selected=sale} label:{
            HStack {
                DwelMotion(name:"GiftUpgraded").frame(width:50,height:50)
                VStack(alignment:.leading) {
                    Text("\(sale.name) №\(sale.serial)").bold()
                    Text("\(sale.variant) · \(sale.seller)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(sale.price) ⭐")
            }
        }
    }
    @ViewBuilder private func sections(_ rows:[Sale])->some View {
        Section("На продаже · \(rows.count)") {
            ForEach(visibleSales) {sale in offer(sale)}
            if rows.isEmpty {Text("Пока никто не продаёт подарки").foregroundStyle(.secondary)}
        }
        Section("Коллекции DwelGram") {
            ForEach(catalog.filter{search.isEmpty || $0.localizedCaseInsensitiveContains(search)},id:\.self) { name in
                let count=rows.filter{$0.name==name}.count
                HStack(spacing:12) {
                    if let i=catalog.firstIndex(of:name) {
                        let glyph=icons[i]
                        if let animation=DwelEmoji.animated[glyph] {
                            DwelMotion(name:animation).frame(width:34,height:34)
                        } else {Text(glyph).font(.title2).frame(width:34,height:34)}
                    }
                    Text(name)
                    Spacer()
                    Text(String(count)).foregroundStyle(.secondary)
                }.contentShape(Rectangle()).onTapGesture{search=search==name ? "" : name}
            }
        }
    }
    private func confirm(_ sale:Sale)->Alert {
        let title=sale.mine ? "Снять с продажи":"Купить за \(sale.price) ⭐"
        let message="\(sale.name) №\(sale.serial) · \(sale.variant)\nПродавец — \(sale.seller)\nТолько внутри DwelGram, без блокчейна."
        return Alert(title:Text("Коллекционный подарок"),message:Text(message),primaryButton:.default(Text(title)){order(sale)},secondaryButton:.cancel(Text("Отмена")))
    }
    var body:some View {
        List {
            if !issue.isEmpty {Text(issue)}
            if let sales {
                sections(sales)
            } else if issue.isEmpty {ProgressView()}
        }.disabled(busy).navigationTitle("Все NFT").searchable(text:$search,prompt:"Подарок или продавец")
        .task{await refresh()}.refreshable{await refresh()}
        .alert(item:$selected,content:confirm)
    }
}

@available(iOS 16.0,*)
struct SellEdition:View {
    let serial:Int
    let api:DwelAPI
    @State private var price=""
    @State private var show=false
    @State private var result=""
    var body:some View {
        Button("Выставить на продажу"){show=true}.buttonStyle(.borderless)
            .alert("Цена в звёздах",isPresented:$show){
                TextField("От 1 до 1 000 000",text:$price).keyboardType(.numberPad)
                Button("Опубликовать"){
                    Task { @MainActor in
                        do {
                            _ = try await api("market/list",["serial":String(serial),"price":price])
                            result="Выставлено за "+price+" ⭐"
                        } catch {result=error.localizedDescription}
                    }
                }.disabled(!(1...1000000).contains(Int(price) ?? 0))
                Button("Отмена",role:.cancel){}
            } message:{Text("Имя продавца будет видно всем. Покупатель получит подарок сразу после оплаты.")}
        if !result.isEmpty {Text(result).font(.caption)}
    }
}
