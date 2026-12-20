import Core
import SwiftUI

/// Visage dessiné sur un carré de couleur : douze variantes originales.
struct Avatar: View {
    static let count = 12
    let index: Int

    private static let colors: [Color] = [.purple, .blue, .red, .green, .orange, .pink, .teal, .indigo,
                                          .yellow, .mint, .brown, .cyan]

    var body: some View {
        let variant = max(0, index) % Self.count
        Canvas { context, size in
            let w = size.width, h = size.height
            let eyeY = h * 0.38
            for x in [w * 0.3, w * 0.7] {
                let r = w * 0.065
                switch variant % 4 {
                case 0: context.fill(Path(ellipseIn: CGRect(x: x - r, y: eyeY - r, width: 2 * r, height: 2 * r)), with: .color(.white))
                case 1: context.fill(Path(roundedRect: CGRect(x: x - r * 0.7, y: eyeY - r * 1.6, width: r * 1.4, height: r * 3.2), cornerRadius: r * 0.7), with: .color(.white))
                case 2: context.fill(Path(CGRect(x: x - r * 1.3, y: eyeY - r * 0.45, width: r * 2.6, height: r * 0.9)), with: .color(.white))
                default:
                    var arc = Path()
                    arc.addArc(center: CGPoint(x: x, y: eyeY + r * 0.5), radius: r * 1.2, startAngle: .degrees(200), endAngle: .degrees(340), clockwise: false)
                    context.stroke(arc, with: .color(.white), style: StrokeStyle(lineWidth: w * 0.045, lineCap: .round))
                }
            }
            var mouth = Path()
            switch variant % 3 {
            case 0:
                mouth.move(to: CGPoint(x: w * 0.28, y: h * 0.63))
                mouth.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.63), control: CGPoint(x: w * 0.5, y: h * 0.86))
                context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: w * 0.055, lineCap: .round))
            case 1:
                mouth.move(to: CGPoint(x: w * 0.3, y: h * 0.62))
                mouth.addLine(to: CGPoint(x: w * 0.7, y: h * 0.62))
                mouth.addQuadCurve(to: CGPoint(x: w * 0.3, y: h * 0.62), control: CGPoint(x: w * 0.5, y: h * 0.92))
                context.fill(mouth, with: .color(.white))
            default:
                mouth.move(to: CGPoint(x: w * 0.32, y: h * 0.7))
                mouth.addQuadCurve(to: CGPoint(x: w * 0.72, y: h * 0.62), control: CGPoint(x: w * 0.55, y: h * 0.76))
                context.stroke(mouth, with: .color(.white), style: StrokeStyle(lineWidth: w * 0.055, lineCap: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .background(Self.colors[variant].gradient)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

/// « Qui regarde ? », au lancement et depuis les réglages.
struct ProfilePicker: View {
    @EnvironmentObject var model: AppModel
    @State private var managing = false
    @State private var editing: Profile?

    #if os(tvOS)
    private let side: CGFloat = 250
    #else
    private let side: CGFloat = 130
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: 40) {
                Text(managing ? "Gérer les profils" : "Qui regarde ?").font(.largeTitle.bold())
                LazyVGrid(columns: [GridItem(.adaptive(minimum: side, maximum: side), spacing: 30)], spacing: 30) {
                    ForEach(model.visibleProfiles) { profile in
                        tile(profile.name) {
                            Avatar(index: profile.avatar)
                                .overlay { if managing { Image(systemName: "pencil.circle.fill").font(.largeTitle) } }
                        } action: {
                            if managing { editing = profile } else { model.choose(profile: profile.id) }
                        }
                    }
                    if model.visibleProfiles.count < Profile.maximum {
                        tile("Ajouter") {
                            RoundedRectangle(cornerRadius: 10).fill(Color(white: 0.15))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(Image(systemName: "plus").font(.largeTitle))
                        } action: {
                            editing = Profile(id: UUID().uuidString, name: "",
                                              avatar: model.visibleProfiles.count, created: Date(), updated: Date())
                        }
                    }
                }
                .frame(maxWidth: side * 4 + 90)
                Button(managing ? "Terminé" : "Gérer les profils") { managing.toggle() }
            }
            .padding(Theme.margin)
            .padding(.top, 60)
            .frame(maxWidth: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .fullScreenCover(item: $editing) { profile in
            ProfileEditor(profile: profile).environmentObject(model)
        }
    }

    private func tile<Picture: View>(_ name: String, @ViewBuilder picture: () -> Picture,
                                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 12) {
                picture().frame(width: side, height: side)
                Text(name).font(.headline).lineLimit(1).frame(width: side)
            }
        }
        .cardStyle()
    }
}

struct ProfileEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var profile: Profile
    @State private var confirming = false

    private var exists: Bool { model.visibleProfiles.contains { $0.id == profile.id } }

    var body: some View {
        NavigationStack {
            Form {
                Section("Surnom") {
                    TextField("Surnom", text: $profile.name)
                }
                Section("Avatar") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 20)], spacing: 20) {
                        ForEach(0..<Avatar.count, id: \.self) { index in
                            Button {
                                profile.avatar = index
                            } label: {
                                Avatar(index: index)
                                    .frame(width: 80, height: 80)
                                    .overlay(RoundedRectangle(cornerRadius: 10)
                                        .stroke(.white, lineWidth: profile.avatar == index ? 4 : 0))
                            }
                            .cardStyle()
                        }
                    }
                    .padding(.vertical, 8)
                }
                Section {
                    Button("Enregistrer") {
                        model.save(profile: profile)
                        dismiss()
                    }
                    .disabled(profile.name.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Annuler") { dismiss() }
                    if exists && profile.id != Profile.mainID {
                        Button("Supprimer ce profil", role: .destructive) { confirming = true }
                    }
                }
            }
            .navigationTitle(exists ? "Modifier le profil" : "Nouveau profil")
            .blackScreen()
            .confirmationDialog("Supprimer « \(profile.name) » et sa progression ?", isPresented: $confirming,
                                titleVisibility: .visible) {
                Button("Supprimer", role: .destructive) {
                    model.delete(profile: profile.id)
                    dismiss()
                }
            }
        }
        .background(Color.black.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }
}
