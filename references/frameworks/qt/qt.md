---
title: "Qt 6: objects, signals, models and deployable desktop applications"
topic: "frameworks/qt/qt"
scope: "How Qt 6 combines QObject ownership, signals and slots, model/view, QML, threads and CMake deployment into maintainable desktop applications"
status: researched
last_verified: 2026-12-13
confidence: medium
sources:
  - https://doc.qt.io/qt-6/object.html
  - https://doc.qt.io/qt-6/objecttrees.html
  - https://doc.qt.io/qt-6/signalsandslots.html
  - https://doc.qt.io/qt-6/model-view-programming.html
  - https://doc.qt.io/qt-6/threads-qobject.html
  - https://doc.qt.io/qt-6/qtqml-index.html
  - https://doc.qt.io/qt-6/deployment.html
  - https://doc.qt.io/qt-6/licensing.html
related:
  - references/application-types/desktop/advanced-desktop.md
  - references/platforms/linux/desktop-frameworks.md
  - references/languages/cpp/cpp.md
---

# Qt 6

Qt is a C++ framework with its own object model, event loop, widget and QML user-interface stacks, threading rules and deployment tools. It is not just a library of widgets. Ownership, signal connections and thread affinity decide whether a Qt application shuts down cleanly, updates views without stale data and stays responsive under load.

This page covers the Qt-specific architecture. Desktop window management, settings migration and platform capability fallbacks belong in `references/application-types/desktop/advanced-desktop.md`. C++ lifetime and ABI mechanics belong in `references/languages/cpp/advanced-c-cpp.md`.

## Contents

- [When to use this page](#when-to-use-this-page)
- [The model](#the-model)
- [Working knowledge](#working-knowledge)
- [Testing and debugging](#testing-and-debugging)
- [Security](#security)
- [Performance](#performance)
- [Failure modes](#failure-modes)
- [Verification](#verification)
- [Sources](#sources)
- [Related](#related)

## When to use this page

- Starting a Qt Widgets, Qt Quick or mixed C++/QML application.
- Deciding whether a feature belongs in C++, QML or a shared model.
- Debugging stale views, cross-thread crashes or objects deleted twice.
- Packaging Qt libraries and plugins for Linux, Windows or macOS.
- Reviewing Qt licensing and redistribution obligations.
- Profiling startup, layout, binding updates or rendering cost.
- Read `references/platforms/linux/desktop-frameworks.md` for toolkit selection and `references/application-types/desktop/advanced-desktop.md` for desktop lifecycle.

## The model

Qt extends C++ with a meta-object system:

```text
QObject
├── parent / children tree       ownership and lifetime
├── meta-object                  class name, properties, signals, slots
├── signals and slots            decoupled communication
├── event loop                   queued events and timers
└── thread affinity              which thread may deliver events
```

A `QObject` can have a parent. When a parent is destroyed, it deletes its children. This is convenient for widgets, models and controllers, but it is not a general replacement for C++ ownership. A stack object must not be given a parent that will delete it later. Heap objects with a parent should not also be owned by a `std::unique_ptr` that will delete them.

Signals announce that something happened. Slots receive a signal. A connection is type-checked with the function-pointer syntax; the older string-based syntax checks at runtime. A signal can connect to many slots, and a signal can connect to another signal. Connections are automatically removed when either object is destroyed, but a connection to a lambda that captures a dangling raw pointer is still a bug.

Qt's event loop delivers events, timers and queued signal calls. A long operation on the GUI thread blocks painting, input and timers. Move blocking work to a worker object with its own thread, return results by queued signal, and keep ownership of the worker explicit.

| Concept | What it controls | Common mistake |
| --- | --- | --- |
| `QObject` parent | Deletion of children | Giving a parent to a stack object |
| Signal | Notification of an event | Blocking work inside the emitting thread |
| Slot | Handler for a signal | Assuming it runs on the receiver's thread |
| Thread affinity | Event delivery for a QObject | Calling a GUI object from a worker |
| Model | Data and change notifications | Resetting the model for every small change |
| Delegate | Painting and editing an item | Putting business rules in the paint method |
| QML engine | Declarative UI and bindings | Loading untrusted QML with full engine access |

## Working knowledge

### Project layout

```text
notes/
├── CMakeLists.txt
├── src/
│   ├── main.cpp
│   ├── application/
│   ├── domain/
│   ├── models/
│   └── platform/
├── qml/
│   ├── Main.qml
│   └── components/
├── resources/
├── tests/
│   ├── unit/
│   └── qml/
└── packaging/
```

Keep domain and application services free of Qt UI types where possible. A `QAbstractItemModel` is an adapter; it should not become the domain model. Put file, network and platform access behind interfaces so tests can replace them.

### CMake and a QObject

```cmake
cmake_minimum_required(VERSION 3.21)
project(notes LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Widgets Qml Quick)

qt_add_executable(notes
    src/main.cpp
    src/models/order_model.cpp
)

target_link_libraries(notes PRIVATE Qt6::Widgets Qt6::Qml Qt6::Quick)
```

`CMAKE_AUTOMOC` scans headers for `Q_OBJECT` and generates the meta-object code. A class with signals or slots but no `Q_OBJECT` will compile in some cases and fail at connect time. Keep the macro in the class declaration, regenerate the build after adding it, and do not put `Q_OBJECT` in a `.cpp` file.

```cpp
class Counter : public QObject {
    Q_OBJECT
    Q_PROPERTY(int value READ value NOTIFY valueChanged)

public:
    explicit Counter(QObject *parent = nullptr) : QObject(parent) {}

    int value() const { return value_; }

public slots:
    void increment() {
        ++value_;
        emit valueChanged();
    }

signals:
    void valueChanged();

private:
    int value_ = 0;
};
```

This is illustrative and was not executed for this batch. Connect with the function-pointer form so the compiler checks the signature:

```cpp
auto *button = new QPushButton("Increment");
auto *counter = new Counter(button);
QObject::connect(button, &QPushButton::clicked, counter, &Counter::increment);
```

The `Q_PROPERTY` has a reader and a change signal. A property without `NOTIFY` forces QML bindings to poll or miss updates. If the property is writable, add a setter that emits the signal only when the value changes.

### Model/view

For lists and tables, implement `QAbstractItemModel` rather than copying rows into widgets. The view asks for row counts, roles and data; the model announces insertions, removals and changes.

```cpp
class OrderModel : public QAbstractListModel {
    Q_OBJECT

public:
    enum Roles { IdRole = Qt::UserRole + 1, TotalRole };

    int rowCount(const QModelIndex &parent = {}) const override {
        return parent.isValid() ? 0 : static_cast<int>(orders_.size());
    }

    QVariant data(const QModelIndex &index, int role) const override {
        if (!index.isValid() || index.row() >= rowCount()) return {};
        const auto &order = orders_[static_cast<std::size_t>(index.row())];
        if (role == IdRole) return order.id;
        if (role == TotalRole) return order.total;
        return {};
    }

private:
    std::vector<Order> orders_;
};
```

For insertion, wrap the mutation in `beginInsertRows()` and `endInsertRows()`. For a changed value, emit `dataChanged()` with the affected roles. Returning a new model or calling `beginResetModel()` for a small edit destroys selection, scroll position and item identity. Use a proxy model for sorting and filtering instead of rebuilding the source.

### QML and C++

QML is a declarative UI language with JavaScript expressions and property bindings. It is effective for animated, touch-friendly and rapidly changing interfaces. It is not a second domain layer.

```cpp
QQmlApplicationEngine engine;
qmlRegisterType<Counter>("Notes", 1, 0, "Counter");
engine.load(QUrl(QStringLiteral("qrc:/qml/Main.qml")));
```

```qml
import QtQuick
import Notes

Window {
    width: 480
    height: 320
    visible: true

    Counter {
        id: counter
        anchors.centerIn: parent
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: counter.top
        text: counter.value
    }
}
```

Expose a typed object or model, not a large untyped context property. Keep JavaScript in QML for presentation logic. File access, network calls, validation and persistence belong in C++ services. A QML binding that calls an expensive C++ getter on every frame is a performance bug; cache the value and emit a change signal.

### Threads and object affinity

Qt objects have thread affinity. A `QObject` should be used from the thread that owns it. Cross-thread connections use queued delivery when the receiver lives in another thread; the receiver's event loop must run for the slot to execute.

```cpp
auto *thread = new QThread(this);
auto *worker = new ImportWorker;
worker->moveToThread(thread);

connect(thread, &QThread::finished, worker, &QObject::deleteLater);
connect(this, &Controller::importRequested, worker, &ImportWorker::run);
connect(worker, &ImportWorker::finished, this, &Controller::onImported);

thread->start();
```

Do not call a worker's method directly from the GUI thread after moving it. Emit a signal or post an event. Do not destroy a `QThread` while it is running. Do not touch widgets, models attached to views or the QML engine from a worker thread. `deleteLater()` is the safe way to delete a QObject from its own thread.

`QThread` subclassing with a custom `run()` is appropriate for a thread that does not need an event loop. For request/response work, a worker object moved to a thread is usually easier to reason about. Use `QtConcurrent` for bounded data-parallel work, not for objects with UI affinity.

### Deployment and licensing

Qt applications need the Qt runtime, platform plugins, image format plugins, QML modules and any third-party libraries. On Windows, `windeployqt` copies the runtime and plugins next to the executable. On macOS, `macdeployqt` creates a bundle and can place frameworks inside it. On Linux, use the distribution packages, a bundled runtime with a supported loader path, or a packaging format that declares the dependencies.

Qt 6's CMake deployment API can generate install and deploy scripts. Prefer the generated deployment step over a hand-copied list of DLLs. Test the installed artifact on a clean machine; a build tree that runs because it can see the development prefix is not a deployment test.

Qt is available under commercial licenses and open-source licenses including LGPLv3 and GPLv3. Some modules and tools have different terms. LGPL use has obligations around relinking, notices and source availability. This page is not legal advice; record the exact Qt version, modules and license in the project's compliance file and review the obligations with the license text.

## Testing and debugging

- Unit-test domain and application code without a `QApplication` where possible.
- Use Qt Test for `QObject` behaviour, event loops, signals and models. `QSignalSpy` records emissions. `QAbstractItemModelTester` checks model invariants.
- Test model insert, remove, move and data-change paths; a model that looks correct in a view can still corrupt selection.
- Use QML TestCase or a small QML harness for bindings, focus and component behaviour. Test with the target Qt version and platform style.
- Run AddressSanitizer and UndefinedBehaviorSanitizer on C++ tests. Qt object lifetime bugs often appear as use-after-free during shutdown.
- Test the packaged artifact with the platform plugin it will use. A missing `xcb`, `wayland`, `windows` or `cocoa` plugin produces a plugin error before the first window.
- For stale views, check the model's change signals before blaming the view. For a frozen UI, check for blocking work on the GUI thread and for a missing event loop.

## Security

| Risk | Control |
| --- | --- |
| Untrusted QML or JavaScript | Do not load untrusted QML into a privileged engine |
| Path traversal | Canonicalise paths and enforce an application root |
| SQL or command injection | Parameterise queries; use argument arrays, not shell strings |
| Secrets in QSettings | Use the OS keyring for credentials; settings are not a vault |
| Malicious plugins | Verify origin, signature and ABI; load only trusted plugin directories |
| Deserialisation of untrusted data | Validate schema and size; avoid polymorphic object construction |
| Network input | Enforce TLS, timeouts, size limits and authentication |
| Logs | Redact tokens, paths and personal data |

QML's JavaScript engine is not a sandbox for hostile code. It can import modules, load files through exposed objects and call into C++. Treat a QML file from a remote source as code execution. If users can install themes or extensions, define a restricted data format and render it with a fixed component set.

## Performance

Measure startup, first window, layout time, binding evaluation, paint time and memory. Common causes of slow Qt applications are rebuilding models, loading large QML trees at startup, doing file or network I/O on the GUI thread, and copying large `QString`/container values in hot paths.

Use `QAbstractItemModel` change signals and proxies instead of resetting. Keep QML bindings cheap and avoid calling a getter that scans a collection on every frame. Use `QQuickWindow` frame signals and Qt's profiler tools to separate binding, layout, scene graph and GPU cost. Bundle only the Qt modules and QML imports the app uses; a full Qt deployment is large.

## Failure modes

| Symptom | Likely cause | Fix |
| --- | --- | --- |
| `undefined reference to vtable` | `Q_OBJECT` added without re-running moc | Reconfigure CMake; ensure AUTOMOC |
| `QObject::connect: No such signal` | String-based signature typo or missing meta-object | Use function-pointer connect; rebuild moc |
| Crash at shutdown | Stack child deleted by parent, or double ownership | Do not parent stack objects; use one owner |
| `Cannot create children for a parent in a different thread` | QObject created with parent in another thread | Create in the owning thread; use `moveToThread` |
| View does not update | Missing `dataChanged`/insert signals | Emit the correct model signals |
| QML type not found | Module not imported or type not registered | Check `qmlRegisterType`, import URI and deployment |
| App runs in build tree only | Qt libraries/plugins not deployed | Run the generated deployment step; test clean machine |
| Platform plugin error | Missing `platforms/` plugin or incompatible Qt | Deploy the plugin and matching runtime |

## Verification

This page is documentation-only. No Qt application, QML component, test or package was built for this batch. When implementing it, verify:

```bash
cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
cmake --build build
ctest --test-dir build --output-on-failure
```

Then run the deployed artifact on each claimed platform, exercise one model edit, one QML binding, one worker-thread result, resize and HiDPI scaling, close and reopen. Record the Qt version, compiler, platform plugin and license configuration. A successful build in the development prefix is not a deployment test.

## Sources

- Qt object model: <https://doc.qt.io/qt-6/object.html>
- Object trees and ownership: <https://doc.qt.io/qt-6/objecttrees.html>
- Signals and slots: <https://doc.qt.io/qt-6/signalsandslots.html>
- Model/view programming: <https://doc.qt.io/qt-6/model-view-programming.html>
- Threads and QObjects: <https://doc.qt.io/qt-6/threads-qobject.html>
- Qt Qml module: <https://doc.qt.io/qt-6/qtqml-index.html>
- Deploying Qt applications: <https://doc.qt.io/qt-6/deployment.html>
- Qt licensing: <https://doc.qt.io/qt-6/licensing.html>

Qt APIs, deployment tools and module licenses are version-sensitive. Resolve the Qt version from the project's CMake configuration and check that version's documentation before relying on a deployment command or license term.

## Related

- `references/application-types/desktop/advanced-desktop.md` — window registry, state, settings, background work and updates.
- `references/platforms/linux/desktop-frameworks.md` — GTK, Qt and other Linux toolkit trade-offs.
- `references/languages/cpp/cpp.md` — C++ object model, build systems and ABI.
