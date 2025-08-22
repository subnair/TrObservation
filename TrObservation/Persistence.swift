import CoreData

struct PersistenceController {
    static let shared = PersistenceController()

    /// A preview-specific controller with in-memory data for SwiftUI Previews.
    static var preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext
        
        let newSchool = School(context: viewContext)
        newSchool.id = UUID()
        newSchool.name = "Preview Academy"

        let newAdmin = User(context: viewContext)
        newAdmin.id = UUID()
        newAdmin.name = "App Admin (Preview)"
        newAdmin.role = UserRole.appAdmin.rawValue
        newAdmin.setPassword("password123")
        newAdmin.school = newSchool
        
        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        return result
    }()

    let container: NSPersistentCloudKitContainer

    init(inMemory: Bool = false) {
        container = NSPersistentCloudKitContainer(name: "TrObservation")
        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        })
        container.viewContext.automaticallyMergesChangesFromParent = true
        
        addInitialDataIfNeeded()
    }
    
    /// Creates the first App Admin user if no users exist.
    private func addInitialDataIfNeeded() {
        let context = container.viewContext
        let fetchRequest: NSFetchRequest<User> = User.fetchRequest()
        
        do {
            let userCount = try context.count(for: fetchRequest)
            if userCount == 0 {
                let newAdmin = User(context: context)
                newAdmin.id = UUID()
                newAdmin.name = "App Admin"
                newAdmin.role = UserRole.appAdmin.rawValue
                newAdmin.setPassword("admin") // Default password
                
                try context.save()
            }
        } catch {
            print("Error checking for initial data: \(error)")
        }
    }
}
