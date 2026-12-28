
import SwiftUI
import UIKit

@MainActor
final class RIAStore: ObservableObject {
    @Published var session: RIASession?
    @Published var products: [RIAProduct] = []
    @Published var receipts: [RIAReceipt] = []
    @Published var busy = false
    @Published var message: String?

    private let api = RIAAPI.shared

    var token: String? { session?.access_token }

    func login(email: String, password: String) async {
        busy = true
        defer { busy = false }

        do {
            let result = try await api.login(email: email, password: password)

            guard try await api.verifyAdmin(
                result.user.id,
                token: result.access_token
            ) else {
                throw RIAError.notAdmin
            }

            session = result
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func logout() {
        session = nil
        products = []
        receipts = []
    }

    func refresh() async {
        guard let token else { return }

        do {
            async let p = api.products(token: token)
            async let r = api.receipts(token: token)

            products = try await p
            receipts = try await r
        } catch {
            message = error.localizedDescription
        }
    }

    func createReceipt(
        customer: String,
        notes: String,
        lines: [RIAReceiptLine]
    ) async -> RIAReceipt? {
        guard let token,
              let userID = session?.user.id else { return nil }

        let total = lines.reduce(Int64(0)) { $0 + $1.total }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd-HHmmss"

        let receipt = NewRIAReceipt(
            receipt_number: "RIA-\(formatter.string(from: Date()))",
            customer_name: customer,
            notes: notes,
            subtotal_ugx: total,
            items: lines,
            created_by: userID
        )

        busy = true
        defer { busy = false }

        do {
            let saved = try await api.saveReceipt(receipt, token: token)
            receipts.insert(saved, at: 0)
            return saved
        } catch {
            message = error.localizedDescription
            return nil
        }
    }

    func addProduct(
        name: String,
        description: String,
        price: Int64,
        category: String,
        imageURL: String
    ) async {
        guard let token else { return }

        busy = true
        defer { busy = false }

        do {
            try await api.addProduct(
                name: name,
                description: description,
                price: price,
                category: category,
                imageURL: imageURL,
                token: token
            )
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func toggle(_ product: RIAProduct) async {
        guard let token else { return }

        do {
            try await api.updateProduct(
                id: product.id,
                active: !product.active,
                token: token
            )
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }

    func delete(_ product: RIAProduct) async {
        guard let token else { return }

        do {
            try await api.deleteProduct(id: product.id, token: token)
            await refresh()
        } catch {
            message = error.localizedDescription
        }
    }
}

struct ContentView: View {
    @StateObject private var store = RIAStore()

    var body: some View {
        Group {
            if store.session == nil {
                LoginScreen()
                    .environmentObject(store)
            } else {
                MainDashboard()
                    .environmentObject(store)
            }
        }
        .background(RIATheme.background.ignoresSafeArea())
        .alert("RIA NAIL BADDIE", isPresented: Binding(
            get: { store.message != nil },
            set: { if !$0 { store.message = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.message ?? "")
        }
    }
}

struct LoginScreen: View {
    @EnvironmentObject var store: RIAStore
    @State private var email = ""
    @State private var password = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 25) {
            Spacer()

            brand

            VStack(alignment: .leading, spacing: 8) {
                Text("Welcome back.")
                    .font(.system(size: 35, design: .serif))
                    .foregroundStyle(RIATheme.cream)

                Text("Sign in to your private admin studio.")
                    .foregroundStyle(RIATheme.muted)
            }

            VStack(spacing: 14) {
                TextField("Administrator email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .riaInput()

                SecureField("Password", text: $password)
                    .riaInput()

                Button {
                    Task {
                        await store.login(email: email, password: password)
                    }
                } label: {
                    HStack {
                        if store.busy { ProgressView().tint(.black) }
                        Text("SIGN IN SECURELY")
                    }
                    .font(.system(size: 12, weight: .bold))
                    .tracking(1.5)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
                    .padding(17)
                    .background(RIATheme.gold, in: RoundedRectangle(cornerRadius: 14))
                }
                .disabled(store.busy || email.isEmpty || password.isEmpty)
            }
            .padding(18)
            .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 22))

            Label("Authorised administrators only", systemImage: "lock.shield")
                .font(.system(size: 11))
                .foregroundStyle(RIATheme.muted)

            Spacer()
            Spacer()
        }
        .padding(24)
        .background(RIATheme.background.ignoresSafeArea())
    }

    private var brand: some View {
        HStack(spacing: 12) {
            Text("R")
                .font(.system(size: 36, design: .serif))
                .foregroundStyle(RIATheme.gold)
                .frame(width: 55, height: 55)
                .background(RIATheme.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))

            VStack(alignment: .leading, spacing: 3) {
                Text("RIA")
                    .font(.system(size: 21, weight: .bold, design: .serif))
                    .tracking(3)
                Text("NAIL BADDIE")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(3)
                    .foregroundStyle(RIATheme.gold)
            }
            .foregroundStyle(RIATheme.cream)
        }
    }
}

extension View {
    func riaInput() -> some View {
        self
            .padding(15)
            .foregroundStyle(RIATheme.cream)
            .tint(RIATheme.gold)
            .background(RIATheme.background, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct MainDashboard: View {
    @EnvironmentObject var store: RIAStore

    var body: some View {
        TabView {
            OverviewScreen()
                .tabItem {
                    Label("Overview", systemImage: "square.grid.2x2")
                }

            ReceiptScreen()
                .tabItem {
                    Label("Receipts", systemImage: "doc.text")
                }

            ProductScreen()
                .tabItem {
                    Label("Products", systemImage: "sparkles")
                }
        }
        .tint(RIATheme.gold)
        .toolbarBackground(RIATheme.card, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

struct OverviewScreen: View {
    @EnvironmentObject var store: RIAStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    heading

                    Text("Your business, beautifully organised.")
                        .font(.system(size: 29, design: .serif))
                        .foregroundStyle(RIATheme.cream)

                    HStack(spacing: 12) {
                        statistic("RECEIPTS", "\(store.receipts.count)")
                        statistic("PRODUCTS", "\(store.products.count)")
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text("RECENT RECEIPTS")
                            .font(.system(size: 10, weight: .bold))
                            .tracking(2)
                            .foregroundStyle(RIATheme.gold)

                        if store.receipts.isEmpty {
                            Text("Your first receipt will appear here.")
                                .foregroundStyle(RIATheme.muted)
                        }

                        ForEach(store.receipts.prefix(4)) { receipt in
                            NavigationLink {
                                ReceiptPreview(receipt: receipt)
                            } label: {
                                receiptRow(receipt)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(17)
                    .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 20))

                    Button(role: .destructive) {
                        store.logout()
                    } label: {
                        Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                            .frame(maxWidth: .infinity)
                            .padding()
                    }
                }
                .padding(20)
            }
            .background(RIATheme.background)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.refresh() }
        }
    }

    private var heading: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("RIA NAIL BADDIE")
                    .font(.system(size: 18, weight: .bold, design: .serif))
                    .tracking(2)
                    .foregroundStyle(RIATheme.cream)
                Text("ADMIN STUDIO")
                    .font(.system(size: 9, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(RIATheme.gold)
            }
            Spacer()
            Image(systemName: "crown")
                .foregroundStyle(RIATheme.gold)
                .font(.system(size: 22))
        }
    }

    private func statistic(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(value)
                .font(.system(size: 30, design: .serif))
                .foregroundStyle(RIATheme.cream)
            Text(title)
                .font(.system(size: 9, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(RIATheme.gold)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(17)
        .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 17))
    }

    private func receiptRow(_ receipt: RIAReceipt) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 5) {
                Text(receipt.receipt_number)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(RIATheme.gold)
                Text(receipt.customer_name)
                    .foregroundStyle(RIATheme.cream)
            }
            Spacer()
            Text(receipt.subtotal_ugx.ugx)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(RIATheme.cream)
        }
        .padding(.vertical, 7)
    }
}

struct ReceiptScreen: View {
    @EnvironmentObject var store: RIAStore
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text("Customer receipts")
                        .font(.system(size: 30, design: .serif))
                        .foregroundStyle(RIATheme.cream)

                    Text("Create and manage customer transactions.")
                        .foregroundStyle(RIATheme.muted)
                        .font(.system(size: 12))

                    Button {
                        showCreate = true
                    } label: {
                        Label("CREATE NEW RECEIPT", systemImage: "plus")
                            .font(.system(size: 12, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(17)
                            .background(RIATheme.gold, in: RoundedRectangle(cornerRadius: 14))
                    }

                    ForEach(store.receipts) { receipt in
                        NavigationLink {
                            ReceiptPreview(receipt: receipt)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(receipt.receipt_number)
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(RIATheme.gold)

                                HStack {
                                    Text(receipt.customer_name)
                                        .foregroundStyle(RIATheme.cream)
                                    Spacer()
                                    Text(receipt.subtotal_ugx.ugx)
                                        .foregroundStyle(RIATheme.cream)
                                        .fontWeight(.semibold)
                                }
                            }
                            .padding(16)
                            .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(20)
            }
            .background(RIATheme.background)
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showCreate) {
                CreateReceiptScreen()
                    .environmentObject(store)
            }
            .refreshable { await store.refresh() }
        }
    }
}

struct CreateReceiptScreen: View {
    @EnvironmentObject var store: RIAStore
    @Environment(\.dismiss) private var dismiss

    @State private var customer = ""
    @State private var notes = ""
    @State private var quantities: [UUID: Int] = [:]
    @State private var customName = ""
    @State private var customPrice = ""

    private var lines: [RIAReceiptLine] {
        store.products.compactMap { product in
            let quantity = quantities[product.id, default: 0]
            guard quantity > 0 else { return nil }

            return RIAReceiptLine(
                product_id: product.id,
                name: product.name,
                unit_price_ugx: product.price_ugx,
                quantity: quantity
            )
        }
    }

    private var total: Int64 {
        lines.reduce(0) { $0 + $1.total }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    Text("New customer receipt")
                        .font(.system(size: 28, design: .serif))
                        .foregroundStyle(RIATheme.cream)

                    TextField("Customer full name", text: $customer)
                        .riaInput()

                    Text("SELECT PRODUCTS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(RIATheme.gold)

                    ForEach(store.products.filter { $0.active }) { product in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(product.name)
                                    .foregroundStyle(RIATheme.cream)
                                Text(product.price_ugx.ugx)
                                    .font(.system(size: 11))
                                    .foregroundStyle(RIATheme.gold)
                            }
                            Spacer()
                            Button {
                                let current = quantities[product.id, default: 0]
                                quantities[product.id] = max(0, current - 1)
                            } label: {
                                Image(systemName: "minus.circle")
                            }
                            Text("\(quantities[product.id, default: 0])")
                                .foregroundStyle(RIATheme.cream)
                                .frame(width: 22)
                            Button {
                                quantities[product.id, default: 0] += 1
                            } label: {
                                Image(systemName: "plus.circle")
                            }
                        }
                        .font(.system(size: 14))
                        .tint(RIATheme.gold)
                        .padding(13)
                        .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 12))
                    }

                    Text("CUSTOM ITEM")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(RIATheme.gold)

                    TextField("Item description", text: $customName)
                        .riaInput()

                    TextField("Price in UGX", text: $customPrice)
                        .keyboardType(.numberPad)
                        .riaInput()

                    Button("ADD CUSTOM ITEM") {
                        guard !customName.isEmpty,
                              let price = Int64(customPrice),
                              price >= 0 else { return }

                        customLines.append(
                            RIAReceiptLine(
                                product_id: nil,
                                name: customName,
                                unit_price_ugx: price,
                                quantity: 1
                            )
                        )

                        customName = ""
                        customPrice = ""
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(RIATheme.gold)

                    ForEach(customLines) { line in
                        HStack {
                            Text(line.name).foregroundStyle(RIATheme.cream)
                            Spacer()
                            Text(line.total.ugx).foregroundStyle(RIATheme.gold)
                            Button {
                                customLines.removeAll { $0.id == line.id }
                            } label: {
                                Image(systemName: "xmark.circle")
                            }
                            .tint(RIATheme.rose)
                        }
                    }

                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                        .riaInput()

                    HStack {
                        Text("TOTAL")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(RIATheme.gold)
                        Spacer()
                        Text((total + customLines.reduce(0) { $0 + $1.total }).ugx)
                            .font(.system(size: 20, weight: .bold, design: .serif))
                            .foregroundStyle(RIATheme.cream)
                    }
                    .padding(16)
                    .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 14))

                    Button {
                        Task {
                            let allLines = lines + customLines
                            guard !customer.trimmingCharacters(in: .whitespaces).isEmpty,
                                  !allLines.isEmpty else {
                                store.message = "Enter the customer name and add at least one item."
                                return
                            }

                            if await store.createReceipt(
                                customer: customer,
                                notes: notes,
                                lines: allLines
                            ) != nil {
                                dismiss()
                            }
                        }
                    } label: {
                        HStack {
                            if store.busy { ProgressView().tint(.black) }
                            Text("SAVE CUSTOMER RECEIPT")
                        }
                        .font(.system(size: 12, weight: .bold))
                        .tracking(1)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(17)
                        .background(RIATheme.gold, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .disabled(store.busy)
                }
                .padding(20)
            }
            .background(RIATheme.background)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .tint(RIATheme.gold)
                }
            }
        }
    }

    @State private var customLines: [RIAReceiptLine] = []
}

struct ProductScreen: View {
    @EnvironmentObject var store: RIAStore
    @State private var name = ""
    @State private var description = ""
    @State private var price = ""
    @State private var category = "Classic"
    @State private var imageURL = ""

    private let categories = ["Classic", "French", "Glam", "Custom"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Product studio")
                        .font(.system(size: 30, design: .serif))
                        .foregroundStyle(RIATheme.cream)

                    Text("ADD A NAIL DESIGN")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(RIATheme.gold)

                    TextField("Product name", text: $name).riaInput()
                    TextField("Description", text: $description).riaInput()
                    TextField("Price in UGX", text: $price)
                        .keyboardType(.numberPad)
                        .riaInput()
                    TextField("Product image URL", text: $imageURL)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .riaInput()

                    Picker("Category", selection: $category) {
                        ForEach(categories, id: \.self) { item in
                            Text(item).tag(item)
                        }
                    }
                    .tint(RIATheme.gold)

                    Button {
                        guard let amount = Int64(price),
                              amount >= 0,
                              !name.isEmpty,
                              URL(string: imageURL)?.scheme == "https" else {
                            store.message = "Enter a product name, valid price and HTTPS image URL."
                            return
                        }

                        Task {
                            await store.addProduct(
                                name: name,
                                description: description,
                                price: amount,
                                category: category,
                                imageURL: imageURL
                            )

                            name = ""
                            description = ""
                            price = ""
                            imageURL = ""
                        }
                    } label: {
                        Text("PUBLISH PRODUCT")
                            .font(.system(size: 11, weight: .bold))
                            .tracking(1)
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity)
                            .padding(16)
                            .background(RIATheme.gold, in: RoundedRectangle(cornerRadius: 13))
                    }

                    Text("YOUR PRODUCTS")
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.5)
                        .foregroundStyle(RIATheme.gold)

                    ForEach(store.products) { product in
                        HStack(spacing: 12) {
                            AsyncImage(url: URL(string: product.image_url ?? "")) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(RIATheme.card)
                            }
                            .frame(width: 55, height: 55)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(product.name)
                                    .foregroundStyle(RIATheme.cream)
                                    .font(.system(size: 13, weight: .semibold))
                                Text(product.price_ugx.ugx)
                                    .foregroundStyle(RIATheme.gold)
                                    .font(.system(size: 11))
                                Text(product.active ? "Published" : "Hidden")
                                    .font(.system(size: 10))
                                    .foregroundStyle(RIATheme.muted)
                            }

                            Spacer()

                            Button {
                                Task { await store.toggle(product) }
                            } label: {
                                Image(systemName: product.active ? "eye.slash" : "eye")
                            }
                            .tint(RIATheme.gold)

                            Button(role: .destructive) {
                                Task { await store.delete(product) }
                            } label: {
                                Image(systemName: "trash")
                            }
                        }
                        .padding(12)
                        .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 15))
                    }
                }
                .padding(20)
            }
            .background(RIATheme.background)
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await store.refresh() }
        }
    }
}

struct ReceiptPreview: View {
    let receipt: RIAReceipt
    @State private var pdfURL: URL?
    @State private var showShare = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 17) {
                Text("RIA NAIL BADDIE")
                    .font(.system(size: 25, weight: .bold, design: .serif))
                    .tracking(2)
                    .foregroundStyle(RIATheme.gold)

                Text("KIREKA, UGANDA")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(2)
                    .foregroundStyle(RIATheme.muted)

                Divider().overlay(RIATheme.gold)

                Text("CUSTOMER RECEIPT")
                    .font(.system(size: 17, weight: .bold, design: .serif))
                    .foregroundStyle(RIATheme.cream)

                Text(receipt.receipt_number)
                    .foregroundStyle(RIATheme.gold)

                Text("Customer: \(receipt.customer_name)")
                    .foregroundStyle(RIATheme.cream)

                ForEach(receipt.items) { item in
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name)
                                .foregroundStyle(RIATheme.cream)
                            Text("\(item.quantity) × \(item.unit_price_ugx.ugx)")
                                .font(.system(size: 10))
                                .foregroundStyle(RIATheme.muted)
                        }
                        Spacer()
                        Text(item.total.ugx)
                            .foregroundStyle(RIATheme.cream)
                    }
                }

                Divider().overlay(RIATheme.gold)

                HStack {
                    Text("TOTAL")
                        .foregroundStyle(RIATheme.gold)
                    Spacer()
                    Text(receipt.subtotal_ugx.ugx)
                        .font(.system(size: 20, weight: .bold, design: .serif))
                        .foregroundStyle(RIATheme.cream)
                }

                if let notes = receipt.notes, !notes.isEmpty {
                    Text("Notes: \(notes)")
                        .font(.system(size: 12))
                        .foregroundStyle(RIATheme.muted)
                }

                Text("Thank you for shopping with RIA NAIL BADDIE.")
                    .font(.system(size: 12, design: .serif))
                    .foregroundStyle(RIATheme.gold)

                Button {
                    do {
                        pdfURL = try ReceiptPDF.make(receipt)
                        showShare = true
                    } catch {
                        print(error)
                    }
                } label: {
                    Label("EXPORT AND SHARE PDF", systemImage: "square.and.arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity)
                        .padding(16)
                        .background(RIATheme.gold, in: RoundedRectangle(cornerRadius: 13))
                }
            }
            .padding(22)
            .background(RIATheme.card, in: RoundedRectangle(cornerRadius: 20))
            .padding(20)
        }
        .background(RIATheme.background)
        .sheet(isPresented: $showShare) {
            if let pdfURL {
                ShareSheet(items: [pdfURL])
            }
        }
    }
}

enum ReceiptPDF {
    static func make(_ receipt: RIAReceipt) throws -> URL {
        let renderer = UIGraphicsPDFRenderer(
            bounds: CGRect(x: 0, y: 0, width: 595, height: 842)
        )

        let data = renderer.pdfData { context in
            context.beginPage()

            let gold = UIColor(red: 0.72, green: 0.55, blue: 0.30, alpha: 1)
            let black = UIColor(red: 0.10, green: 0.09, blue: 0.10, alpha: 1)

            func draw(_ text: String, x: CGFloat, y: CGFloat,
                      size: CGFloat, color: UIColor, bold: Bool = false) {
                let font = bold
                    ? UIFont.boldSystemFont(ofSize: size)
                    : UIFont.systemFont(ofSize: size)

                (text as NSString).draw(
                    at: CGPoint(x: x, y: y),
                    withAttributes: [
                        .font: font,
                        .foregroundColor: color
                    ]
                )
            }

            draw("RIA NAIL BADDIE", x: 45, y: 50, size: 26, color: gold, bold: true)
            draw("KIREKA, UGANDA", x: 45, y: 86, size: 10, color: black)
            draw("CUSTOMER RECEIPT", x: 45, y: 140, size: 17, color: black, bold: true)
            draw(receipt.receipt_number, x: 45, y: 170, size: 11, color: gold)
            draw("Customer: \(receipt.customer_name)", x: 45, y: 200, size: 12, color: black)

            var y: CGFloat = 255

            draw("ITEM", x: 45, y: y, size: 10, color: gold, bold: true)
            draw("QTY", x: 355, y: y, size: 10, color: gold, bold: true)
            draw("TOTAL", x: 440, y: y, size: 10, color: gold, bold: true)

            y += 30

            for item in receipt.items {
                draw(item.name, x: 45, y: y, size: 11, color: black)
                draw("\(item.quantity)", x: 355, y: y, size: 11, color: black)
                draw(item.total.ugx, x: 440, y: y, size: 11, color: black)
                y += 27
            }

            y += 25
            draw("TOTAL: \(receipt.subtotal_ugx.ugx)", x: 350, y: y, size: 16, color: gold, bold: true)
            y += 55
            draw("Thank you for shopping with RIA NAIL BADDIE.", x: 45, y: y, size: 11, color: black)
            draw("+256 742 233 096", x: 45, y: y + 22, size: 10, color: black)
        }

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(receipt.receipt_number).pdf")

        try data.write(to: url, options: .atomic)
        return url
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(
        _ controller: UIActivityViewController,
        context: Context
    ) {}
}
