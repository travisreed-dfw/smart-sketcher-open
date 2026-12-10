import OpenSketcherCore
import SketcherKit
import SwiftUI

/// One lesson: the step controller, the user's cover photo and name for it, and a
/// way to jump to any step. Opening this screen starts the lesson on the projector.
struct LessonView: View {
    let app: AppModel
    let id: CartridgeID
    let lesson: Int
    @State private var name = ""
    @State private var isTakingCover = false

    private var model: CartridgesModel { app.cartridges }
    private let columns = [GridItem(.adaptive(minimum: 52, maximum: 72), spacing: 8)]

    private var isHere: Bool { model.isInserted(id) && model.position?.lesson == lesson }
    private var step: Int? { isHere ? model.position?.step : nil }

    var body: some View {
        let folder = model.store.folder(id)
        let info = folder?.lesson(lesson) ?? CartridgeLesson()
        Form {
            Section {
                VStack(spacing: 12) {
                    Text(stepText(count: info.stepCount))
                        .font(.title2.bold())
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .accessibilityAddTraits(.updatesFrequently)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { controls }.fixedSize()
                        VStack(spacing: 8) { controls }
                    }
                    .lineLimit(1)
                    .disabled(!isHere || model.isWorking)
                    if model.isWorking { ProgressView().accessibilityLabel(tr("Waiting for the projector")) }
                }
                .padding(.vertical, 4)
                if !model.isInserted(id) {
                    Label(tr("Put this cartridge in the projector to use its lessons."), systemImage: "info.circle")
                        .foregroundStyle(Palette.secondaryText)
                }
                if let failure = model.failure {
                    Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.secondaryText)
                }
            } header: {
                Text(tr("On the Projector")).accessibilityAddTraits(.isHeader)
            }

            if let count = info.stepCount, count > 1 {
                Section {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(1...count, id: \.self) { number in
                            Button { Task { await model.jump(to: number, of: count); announce(count) } } label: {
                                Text("\(number)").monospacedDigit().frame(maxWidth: .infinity, minHeight: 28)
                            }
                            .buttonStyle(.bordered)
                            .tint(number == step ? Palette.accent : .secondary)
                            .accessibilityLabel(tr("Step %@", "\(number)"))
                            .accessibilityAddTraits(number == step ? .isSelected : [])
                        }
                    }
                    .disabled(!isHere || model.isWorking)
                } header: {
                    Text(tr("Steps")).accessibilityAddTraits(.isHeader)
                } footer: {
                    Text(tr("The projector moves one step at a time, so a far step takes a moment.")).footnoteStyle()
                }
            }

            Section {
                if let folder {
                    CoverImage(url: model.store.coverURL(lesson: lesson, in: folder)) {
                        Image(systemName: "camera").font(.title).foregroundStyle(Palette.secondaryText)
                    }
                    .frame(maxWidth: 320)
                    .frame(maxWidth: .infinity)
                }
                Button { isTakingCover = true } label: { Label(CoverPhoto.actionTitle, systemImage: "camera") }
                if info.coverFile != nil {
                    Button(role: .destructive) {
                        app.attempt { try model.store.removeLessonCover(lesson, in: id) }
                    } label: { Label(tr("Remove Cover"), systemImage: "trash") }
                }
                TextField(tr("Name (optional)"), text: $name)
                    .onSubmit { saveName() }
            } header: {
                Text(tr("Your Cover and Name")).accessibilityAddTraits(.isHeader)
            } footer: {
                Text(tr("A photo of the finished drawing makes this lesson easy to find again.")).footnoteStyle()
            }
        }
        .formStyle(.grouped)
        .navigationTitle(info.name ?? tr("Lesson %@", "\(lesson)"))
        .task {
            name = info.name ?? ""
            guard model.hasProjector else { return }
            await model.refresh()
            if !isHere { await model.open(lesson: lesson, in: id) }
        }
        .onDisappear { saveName() }
        .coverPhotoPicker(isPresented: $isTakingCover) { data in
            app.attempt { try model.store.setLessonCover(data, lesson: lesson, in: id) }
        } failed: { app.report($0) }
    }

    @ViewBuilder private var controls: some View {
        Button { Task { await model.previous(); announce(nil) } } label: {
            controlLabel(tr("Previous"), "backward.frame")
        }
        .secondaryButton()
        Button { Task { await model.replay() } } label: {
            controlLabel(tr("Replay"), "arrow.counterclockwise")
        }
        .secondaryButton()
        Button { Task { await model.next(); announce(nil) } } label: {
            controlLabel(tr("Next"), "forward.frame")
        }
        .primaryButton()
    }

    /// Not a `Label`: inside a form row a label loses its title and its icon takes
    /// the accent colour, which made Next a blank blue button.
    private func controlLabel(_ title: String, _ symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).accessibilityHidden(true)
            Text(title)
        }
    }

    private func stepText(count: Int?) -> String {
        guard let step else { return tr("Not started") }
        if let count { return tr("Step %@ of %@", "\(step)", "\(count)") }
        return tr("Step %@", "\(step)")
    }

    private func announce(_ count: Int?) {
        let known = count ?? model.store.folder(id)?.lesson(lesson).stepCount
        Announcer.say(stepText(count: known))
    }

    private func saveName() {
        guard model.store.folder(id) != nil, (model.store.folder(id)?.lesson(lesson).name ?? "") != name else { return }
        app.attempt { try model.store.renameLesson(lesson, in: id, to: name) }
    }
}
