import Foundation
import Security

struct DeviceSession: Codable {
    let server: String
    let number: String
    let token: String
    var display:String? = nil

    private static var query:[String:Any] {
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:Bundle.main.bundleIdentifier ?? "org.dwelgram.mobile",
         kSecAttrAccount as String:"active-session"]
    }

    static func accounts()->[DeviceSession] {
        var request=query
        request[kSecReturnData as String]=true
        var item:CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary,&item)==errSecSuccess,
              let data=item as? Data else{return []}
        if let list=try? JSONDecoder().decode([Self].self,from:data){return list}
        if let legacy=try? JSONDecoder().decode(Self.self,from:data){return [legacy]}
        return []
    }
    static func restore()->DeviceSession? {accounts().first}
    private static func write(_ accounts:[DeviceSession])->Bool {
        if accounts.isEmpty {
            let result=SecItemDelete(query as CFDictionary)
            return result==errSecSuccess || result==errSecItemNotFound
        }
        guard let data=try? JSONEncoder().encode(accounts) else{return false}
        let changes:[String:Any]=[kSecValueData as String:data,kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let result=SecItemUpdate(query as CFDictionary,changes as CFDictionary)
        if result==errSecItemNotFound {
            return SecItemAdd(query.merging(changes){_,value in value} as CFDictionary,nil)==errSecSuccess
        }
        return result==errSecSuccess
    }
    static func remove(token:String) { _ = write(accounts().filter{$0.token != token}) }
    func save()->Bool {
        Self.write([self]+Self.accounts().filter{$0.server != server || $0.number != number})
    }
}
