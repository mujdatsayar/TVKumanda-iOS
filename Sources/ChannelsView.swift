import SwiftUI

enum ChannelFilter: String, CaseIterable, Identifiable {
    case all = "Tümü"
    case favorites = "Favoriler"
    case hd = "HD / 4K"
    case news = "Haber"
    case sport = "Spor"
    case kids = "Çocuk"
    var id: String { rawValue }
}

struct ChannelsView: View {
    @EnvironmentObject var manager: TVConnectionManager
    @State private var searchText: String = ""
    @State private var selectedFilter: ChannelFilter = .all

    private var filteredChannels: [TVChannel] {
        manager.channels.filter { ch in
            let matchesFilter: Bool
            switch selectedFilter {
            case .all: matchesFilter = true
            case .favorites: matchesFilter = manager.favoriteChannels.contains(ch.majorCh)
            case .hd: matchesFilter = ch.isHD
            case .news:
                let u = ch.name.uppercased()
                matchesFilter = u.contains("HABER") || u.contains("CNN") || u.contains("NTV") || u.contains("AHABER") || u.contains("A HABER") || u.contains("TGRT") || u.contains("HALK") || u.contains("TELE")
            case .sport:
                let u = ch.name.uppercased()
                matchesFilter = u.contains("SPOR") || u.contains("BEIN") || u.contains("SPORT") || u.contains("TJK") || u.contains("T.A.Y")
            case .kids:
                let u = ch.name.uppercased()
                matchesFilter = u.contains("COCUK") || u.contains("ÇOCUK") || u.contains("CARTOON") || u.contains("MINIKA") || u.contains("MİNİKA") || u.contains("DISNEY")
            }

            let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if q.isEmpty { return matchesFilter }
            return matchesFilter && (ch.name.lowercased().contains(q) || String(ch.majorCh).contains(q))
        }
    }

    var body: some View {
        VStack(spacing: 10) {
            topChannelHeader

            // Search bar
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("Kanal adı veya numarası ara", text: $searchText)
                    .textInputAutocapitalization(.never)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .tvGlassCard(cornerRadius: 16, interactive: false)
            .padding(.horizontal, 16)

            // Filter chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ChannelFilter.allCases) { f in
                        let selected = selectedFilter == f
                        Button {
                            Haptics.light()
                            selectedFilter = f
                        } label: {
                            Text(f.rawValue)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(selected ? .white : .secondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .tvGlassCapsule(interactive: true, tintColor: selected ? TVPalette.accentCyan : nil)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }

            if manager.channels.isEmpty {
                emptyChannelsView
            } else if filteredChannels.isEmpty {
                Spacer()
                Text("Eşleşen kanal bulunamadı.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredChannels) { ch in
                            ChannelRow(
                                channel: ch,
                                isCurrent: manager.currentChannelMajor == ch.majorCh,
                                isFavorite: manager.favoriteChannels.contains(ch.majorCh),
                                onSelect: { manager.switchChannel(to: ch) },
                                onFavorite: { manager.toggleFavoriteChannel(ch.majorCh) }
                            )
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 104)
                }
            }
        }
        .padding(.top, 8)
    }

    private var topChannelHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("TV Kanalları")
                    .font(.title2.bold())
                Text(manager.channels.isEmpty ? "TV bağlandığında kanallar otomatik çekilir" : "\(manager.channels.count) kanal yüklü")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()

            Menu {
                ForEach(ChannelSwitchMode.allCases) { mode in
                    Button {
                        manager.setChannelSwitchMode(mode)
                    } label: {
                        HStack {
                            Text(mode.rawValue)
                            if manager.channelSwitchMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.subheadline)
                    .frame(width: 38, height: 38)
                    .tvGlassCapsule(interactive: true)
            }

            Button {
                Task { await manager.refreshChannels() }
            } label: {
                Group {
                    if manager.isLoadingChannels {
                        ProgressView().tint(TVPalette.accentCyan)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.subheadline.weight(.bold))
                    }
                }
                .frame(width: 38, height: 38)
                .tvGlassCapsule(interactive: true)
            }
        }
        .padding(.horizontal, 16)
    }

    private var emptyChannelsView: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(systemName: "tv.and.mediabox")
                .font(.system(size: 46))
                .foregroundStyle(TVPalette.accentCyan.opacity(0.8))
            Text("Kanal Listesi Henüz Çekilmedi")
                .font(.headline)
            Text("Televizyona bağlandığınızda tüm uydu/TV kanallarınız otomatik olarak burada listelenir.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button {
                if manager.connectionState.isConnected {
                    Task { await manager.refreshChannels() }
                } else {
                    manager.showConnectionSheet = true
                }
            } label: {
                Text(manager.connectionState.isConnected ? "Kanalları Şimdi Çek" : "TV'ye Bağlan")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .tvGlassCapsule(interactive: true, tintColor: TVPalette.accentCyan)
            }
            Spacer()
        }
    }
}

struct ChannelRow: View {
    let channel: TVChannel
    let isCurrent: Bool
    let isFavorite: Bool
    let onSelect: () -> Void
    let onFavorite: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onSelect) {
                HStack(spacing: 12) {
                    Text("\(channel.majorCh)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isCurrent ? .white : TVPalette.accentCyan)
                        .frame(width: 48, height: 38)
                        .background(
                            isCurrent ? TVPalette.accentCyan.opacity(0.35) : TVPalette.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(channel.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isCurrent ? TVPalette.accentCyan : .white)
                            .lineLimit(1)
                        if isCurrent {
                            Text("Şu An Açık")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(TVPalette.accentGreen)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onFavorite) {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isFavorite ? .yellow : .secondary)
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .tvGlassCard(cornerRadius: 16, interactive: true, tintColor: isCurrent ? TVPalette.accentCyan.opacity(0.18) : nil)
    }
}
