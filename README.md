# Multi Task Master

Multi Task Master is a native macOS app for organizing projects, tracking progress, and comparing the work you planned with the work you logged.

- **Home** shows active tasks, effort estimates, deadlines, and milestones. Expand a task to edit it, delete it, or archive it when complete.
- **Plan Today** sets hours and a target percentage or milestone. **Check In** records actual hours, completion, and milestone status in place on Home.
- **Add Task** captures dates, estimated effort, ordered milestones, color, and urgency.
- **Analytics** shows logged hours, the monthly goal calendar, and an archive of completed projects.

## Build and run

Requires macOS 14 or later and Swift 6 (Xcode or the Apple Command Line Tools).

```sh
./scripts/package-macos.sh
open "dist/Multi Task Master.app"
```

To try the sample workflow or run the smoke check:

```sh
"dist/Multi Task Master.app/Contents/MacOS/MultiTaskMaster" --demo
"dist/Multi Task Master.app/Contents/MacOS/MultiTaskMaster" --self-test
```

The regular app starts with an empty library. Its records are stored locally in `~/Library/Application Support/MultiTaskMaster/tasks.json`. Demo mode opens a sample library in an isolated temporary folder.

The packaging script also produces an ad-hoc signed ZIP under `dist/` for the Mac architecture that built it. The archive is intended for local testing. SwiftPM users can also run `swift run MultiTaskMaster` with a matching SwiftPM toolchain.

## Design and requirements

- [Figma high-fidelity design](https://www.figma.com/design/wytm0ZqPggCihfpBxEcXbW/Multi-Task-Manger?node-id=9-163)
- [Clickable prototype](https://www.figma.com/proto/wytm0ZqPggCihfpBxEcXbW/Multi-Task-Manger?node-id=16-917&starting-point-node-id=16-917)
- [Product requirements (Word)](docs/Multi-Task-Master-PRD.docx)
