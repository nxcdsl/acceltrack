import SwiftUI

struct VehicleSheet: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    @State private var text: String = ""
    @FocusState private var focused: Bool

    private let presets = ["我的车", "Model 3", "SU7", "汉 EV", "911", "Model Y", "M4", "GTI"]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.bg.ignoresSafeArea()

                VStack(alignment: .leading, spacing: 16) {
                    Text("本次测试的车辆名称会显示在界面顶部，并保存到成绩记录里。")
                        .font(.system(size: 12))
                        .foregroundColor(Theme.dim)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField("车辆名称", text: $text)
                        .focused($focused)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .padding(13)
                        .background(Theme.card)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .submitLabel(.done)
                        .onSubmit { save() }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("快速选择")
                            .font(.system(size: 11))
                            .foregroundColor(Theme.dim)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(presets, id: \.self) { p in
                                    Button {
                                        text = p
                                    } label: {
                                        Text(p)
                                            .font(.system(size: 12, weight: .semibold))
                                            .foregroundColor(text == p ? .black : Theme.text)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 8)
                                            .background(Capsule().fill(text == p ? Theme.orange : Theme.card))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    Spacer()

                    Button(action: save) {
                        Text("保存")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.black)
                            .frame(maxWidth: .infinity)
                            .frame(height: 52)
                            .background(Capsule().fill(Theme.orange))
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)
            }
            .navigationTitle("车辆")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundColor(Theme.orange)
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            text = settings.vehicleName
            focused = true
        }
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        settings.vehicleName = trimmed.isEmpty ? "我的车" : trimmed
        dismiss()
    }
}
