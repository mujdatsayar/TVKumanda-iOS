import SwiftUI

struct KeyboardAndAppsView: View {
    enum Mode {
        case keyboard
        case apps
    }
    let mode: Mode

    @EnvironmentObject var manager: TVConnectionManager
    @State private var inputText: String = ""
    @State private var browserQuery: String = ""
    @FocusState private var keyboardFocused: Bool

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                if mode == .keyboard {
                    keyboardSection
                } else {
                    appsAndSourcesSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 108)
        }
    }

    private var keyboardSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Akıllı Klavye & Trackpad")
                    .font(.title2.bold())
                Text("TV Tarayıcısı ve Samsung sistem arama kutularına doğrudan yazar. (Not: 2015 model YouTube uygulaması harici klavyeyi desteklemez; YouTube için alttaki Trackpad veya telefondaki YouTube 'TV'de İzle' özelliğini kullanabilirsiniz.)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                TextField("TV'ye yazılacak metin...", text: $inputText)
                    .focused($keyboardFocused)
                    .submitLabel(.send)
                    .onSubmit {
                        sendCurrentText(enter: true)
                    }
                    .padding(14)
                    .background(TVPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                Button {
                    manager.sendKey(.backspace)
                } label: {
                    Image(systemName: "delete.left.fill")
                        .font(.title3)
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .tvGlassCard(cornerRadius: 14, interactive: true)
                }
                .buttonStyle(TactilePressStyle())
            }

            HStack(spacing: 10) {
                Button {
                    sendCurrentText(enter: false)
                } label: {
                    Label("Metni Yaz", systemImage: "paperplane.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentViolet)
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    sendCurrentText(enter: true)
                } label: {
                    Label("Yaz ve Onayla (OK)", systemImage: "return")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentCyan)
                }
                .buttonStyle(TactilePressStyle())
            }

            // Browser / YouTube direct URL/Search card
            VStack(alignment: .leading, spacing: 10) {
                Text("TV Web Tarayıcısında Aç / Google'da Ara")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                HStack(spacing: 10) {
                    TextField("youtube.com veya aranacak kelime...", text: $browserQuery)
                        .textInputAutocapitalization(.never)
                        .padding(12)
                        .background(TVPalette.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    Button {
                        let q = browserQuery
                        browserQuery = ""
                        manager.openBrowser(q)
                    } label: {
                        Text("Aç")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 12)
                            .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentCyan)
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
            .padding(14)
            .tvGlassCard(cornerRadius: 20, interactive: false)

            TrackpadDeck(height: 185)
                .environmentObject(manager)
        }
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                keyboardFocused = true
            }
        }
    }

    private func sendCurrentText(enter: Bool) {
        let trimmed = inputText.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else {
            if enter { manager.sendKey(.enter) }
            return
        }
        manager.sendText(trimmed, pressEnter: enter)
        inputText = ""
    }

    private var appsAndSourcesSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Uygulamalar & Kaynaklar")
                    .font(.title2.bold())
                Text("Televizyonunuzdaki uygulamalara ve girişlere tek dokunuşla geçin.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                appCard(title: "YouTube", subtitle: "Video & Müzik", icon: "play.rectangle.fill", color: .red) {
                    manager.launchApp("YouTube", title: "YouTube")
                }
                appCard(title: "Netflix", subtitle: "Film & Dizi", icon: "film.fill", color: TVPalette.accentPink) {
                    manager.launchApp("Netflix", title: "Netflix")
                }
                appCard(title: "Prime Video", subtitle: "Amazon TV", icon: "tv.circle.fill", color: TVPalette.accentCyan) {
                    manager.launchApp("PrimeVideo", title: "Prime Video")
                }
                appCard(title: "Web Tarayıcı", subtitle: "Google Ana Sayfa", icon: "safari.fill", color: TVPalette.accentViolet) {
                    manager.openBrowser("https://www.google.com")
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("Giriş ve Sistem Kısayolları")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)

                HStack(spacing: 10) {
                    sourcePill(title: "TV / Uydu", icon: "antenna.radiowaves.left.and.right") {
                        manager.sendKey(.tv)
                    }
                    sourcePill(title: "Kaynak Menüsü", icon: "rectangle.on.rectangle") {
                        manager.sendKey(.source)
                    }
                }
                HStack(spacing: 10) {
                    sourcePill(title: "Smart Hub", icon: "sparkles.tv") {
                        manager.sendKey(.home)
                    }
                    sourcePill(title: "Araçlar / Ayar", icon: "wrench.and.screwdriver.fill") {
                        manager.sendKey(.tools)
                    }
                }
            }
        }
    }

    private func appCard(title: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .tvGlassCard(cornerRadius: 22, interactive: true)
        }
        .buttonStyle(TactilePressStyle())
    }

    private func sourcePill(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(TVPalette.accentCyan)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .tvGlassCard(cornerRadius: 16, interactive: true)
        }
        .buttonStyle(TactilePressStyle())
    }
}
