import SwiftUI
import CoreData
import Charts

// MARK: - ViewModels
@MainActor
class AppViewModel: ObservableObject {
    @Published var currentUser: User?
    @Published var isAuthenticated = false
    
    func login(user: User) {
        currentUser = user
        isAuthenticated = true
    }

    func logout() {
        currentUser = nil
        isAuthenticated = false
    }
}

// MARK: - Data Models
enum UserRole: String, Codable, CaseIterable, Identifiable {
    var id: Self { self }
    case appAdmin = "App Admin"
    case superAdmin = "Super Admin"
    case assessor = "Assessor"
    case teacher = "Teacher"
}

extension User {
    var teacherArray: [User] {
        let set = linkedTeachers as? Set<User> ?? []
        return set.sorted { $0.name ?? "" < $1.name ?? "" }
    }
    
    var roleEnum: UserRole {
        get { UserRole(rawValue: self.role ?? "") ?? .teacher }
        set { self.role = newValue.rawValue }
    }
    
    func setPassword(_ newPassword: String) {
        self.password = String(newPassword.hash)
        self.forcePasswordChange = false
    }
    
    func verifyPassword(_ passwordToTest: String) -> Bool {
        return self.password == String(passwordToTest.hash)
    }

    public var lessonObservationArray: [LessonObservation] {
        let set = lessonObservations as? Set<LessonObservation> ?? []
        return set.sorted { $0.date ?? Date() > $1.date ?? Date() }
    }
}

extension School {
    public var usersArray: [User] {
        let set = users as? Set<User> ?? []
        return set.sorted { $0.name ?? "" < $1.name ?? "" }
    }
}

extension LessonObservation {
    public var criteriaArray: [LessonCriterion] {
        let set = observationCriteria as? Set<LessonCriterion> ?? []
        return set.sorted { $0.name ?? "" < $1.name ?? "" }
    }
}


// MARK: - Main App View
struct ContentView: View {
    @StateObject private var viewModel = AppViewModel()
    
    var body: some View {
        if viewModel.isAuthenticated {
            MainView().environmentObject(viewModel)
        } else {
            LoginView().environmentObject(viewModel)
        }
    }
}

// MARK: - Glassmorphism View Modifier
struct GlassmorphicViewModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding()
            .background(.ultraThinMaterial)
            .cornerRadius(15)
            .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 10)
            .overlay(
                RoundedRectangle(cornerRadius: 15)
                    .stroke(.linearGradient(colors:[.white.opacity(0.5), .clear, .white.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
            )
    }
}

// MARK: - Login Flow
struct LoginView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject var viewModel: AppViewModel
    
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \User.name, ascending: true)])
    private var allUsers: FetchedResults<User>
    
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \School.name, ascending: true)])
    private var schools: FetchedResults<School>
    
    @State private var selectedRole: UserRole = .appAdmin
    @State private var selectedSchool: School?
    @State private var selectedUser: User?
    @State private var username = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var showContactAlert = false

    var usersForRoleAndSchool: [User] {
        guard let school = selectedSchool else { return [] }
        return allUsers.filter { $0.roleEnum == selectedRole && $0.school == school }
    }

    var body: some View {
        NavigationView {
            ZStack {
                LinearGradient(gradient: Gradient(colors: [Color.blue.opacity(0.4), Color.purple.opacity(0.4)]), startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("Welcome")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    VStack {
                        Picker("Role", selection: $selectedRole) {
                            ForEach(UserRole.allCases) { role in Text(role.rawValue).tag(role) }
                        }
                        .pickerStyle(SegmentedPickerStyle())

                        if selectedRole == .appAdmin {
                            TextField("Username", text: $username)
                                .textFieldStyle(.roundedBorder)
                                .autocapitalization(.none)
                        } else {
                            Picker("School", selection: $selectedSchool) {
                                Text("Select a School").tag(nil as School?)
                                ForEach(schools, id: \.self) { school in
                                    Text(school.name ?? "Unnamed School").tag(school as School?)
                                }
                            }
                            
                            if selectedSchool != nil {
                                if usersForRoleAndSchool.isEmpty {
                                    Text("No users for this role in the selected school.")
                                        .foregroundColor(.white.opacity(0.8))
                                } else {
                                    Picker("User", selection: $selectedUser) {
                                        ForEach(usersForRoleAndSchool, id: \.self) { user in
                                            Text(user.name ?? "Unknown User").tag(user as User?)
                                        }
                                    }
                                }
                            }
                        }
                        
                        if selectedRole == .superAdmin || selectedRole == .appAdmin {
                            SecureField("Password", text: $password)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    .modifier(GlassmorphicViewModifier())

                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .padding()
                            .background(.white.opacity(0.8))
                            .cornerRadius(10)
                    }

                    Button(action: performLogin) {
                        Text("Login")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                            .shadow(radius: 5)
                    }
                    .disabled(isLoginDisabled())
                    .padding(.horizontal)
                    
                    Button("Request Access") {
                        showContactAlert = true
                    }
                    .padding()
                    .foregroundColor(.white)

                }
                .padding()
            }
            .navigationBarHidden(true)
            .alert("Contact Us", isPresented: $showContactAlert) {
                Button("OK", role: .cancel) { }
            } message: {
                Text("To set up a new school, please contact the administrator at:\n\ninfo@transform-ed.in")
            }
            .onChange(of: selectedRole) {
                resetFields()
            }
            .onChange(of: selectedSchool) {
                selectedUser = usersForRoleAndSchool.first
            }
        }
    }
    
    private func isLoginDisabled() -> Bool {
        if selectedRole == .appAdmin {
            return username.isEmpty || password.isEmpty
        }
        return selectedUser == nil
    }
    
    private func resetFields() {
        selectedUser = nil
        selectedSchool = nil
        errorMessage = nil
        password = ""
        username = ""
    }
    
    private func performLogin() {
        errorMessage = nil
        
        if selectedRole == .appAdmin {
            let fetchRequest: NSFetchRequest<User> = User.fetchRequest()
            fetchRequest.predicate = NSPredicate(format: "name == %@ AND role == %@", username, UserRole.appAdmin.rawValue)
            
            do {
                let matchingUsers = try viewContext.fetch(fetchRequest)
                if let user = matchingUsers.first, user.verifyPassword(password) {
                    viewModel.login(user: user)
                } else {
                    errorMessage = "Invalid username or password."
                }
            } catch {
                errorMessage = "An error occurred during login."
            }
            return
        }
        
        guard let user = selectedUser else {
            errorMessage = "Please select a user."
            return
        }
        
        if user.forcePasswordChange {
            viewModel.login(user: user)
            return
        }
        
        if user.roleEnum == .superAdmin {
            if user.verifyPassword(password) {
                viewModel.login(user: user)
            } else {
                errorMessage = "Incorrect password."
            }
        } else {
            viewModel.login(user: user)
        }
    }
}

struct MainView: View {
    @EnvironmentObject var viewModel: AppViewModel

    var body: some View {
        Group {
            if let user = viewModel.currentUser {
                if user.forcePasswordChange {
                    ForcePasswordChangeView(user: user)
                } else {
                    switch user.roleEnum {
                    case .appAdmin: AppAdminDashboard()
                    case .superAdmin: SuperAdminDashboard()
                    case .assessor: AssessorDashboard(currentAssessor: user)
                    case .teacher: TeacherDashboard(currentTeacher: user)
                    }
                }
            } else {
                ProgressView()
            }
        }
    }
}

// MARK: - App Admin Views
struct AppAdminDashboard: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var isEditingAccount = false
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("Global Management")) {
                    NavigationLink(destination: SchoolManagementView()) {
                        Label("Manage Schools", systemImage: "building.2.fill")
                    }
                }
                Section(header: Text("Account")) {
                    Button(action: { isEditingAccount = true }) {
                        Label("Manage Account", systemImage: "person.crop.circle")
                    }
                }
            }
            .navigationTitle("App Admin")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Logout") { viewModel.logout() }
                }
            }
            .sheet(isPresented: $isEditingAccount) {
                if let user = viewModel.currentUser {
                    EditUserView(user: user)
                }
            }
        }
    }
}


struct SchoolManagementView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \School.name, ascending: true)])
    private var schools: FetchedResults<School>
    
    @State private var isAddingSchool = false
    
    var body: some View {
        List {
            ForEach(schools) { school in
                NavigationLink(destination: SchoolDetailView(school: school)) {
                    Text(school.name ?? "Unnamed School")
                }
            }
            .onDelete(perform: deleteSchools)
        }
        .navigationTitle("Schools")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { isAddingSchool = true }) { Image(systemName: "plus") }
            }
            ToolbarItem(placement: .navigationBarLeading) { EditButton() }
        }
        .sheet(isPresented: $isAddingSchool) { AddSchoolView() }
    }
    
    private func deleteSchools(offsets: IndexSet) {
        withAnimation {
            offsets.map { schools[$0] }.forEach(viewContext.delete)
            do {
                try viewContext.save()
            } catch {
                print("Error deleting school: \(error)")
            }
        }
    }
}

struct SchoolDetailView: View {
    @ObservedObject var school: School
    
    var body: some View {
        List {
            Section("Super Admins") {
                ForEach(school.usersArray.filter { $0.roleEnum == .superAdmin }) { user in
                    Text(user.name ?? "")
                }
            }
        }
        .navigationTitle(school.name ?? "")
    }
}

struct AddSchoolView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    @State private var schoolName = ""
    @State private var adminName = ""
    @State private var adminPassword = ""
    
    var body: some View {
        NavigationView {
            Form {
                Section("School Details") {
                    TextField("School Name", text: $schoolName)
                }
                Section("Initial Super Admin") {
                    TextField("Admin Full Name", text: $adminName)
                    SecureField("Admin Password", text: $adminPassword)
                }
            }
            .navigationTitle("Add New School")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        addSchoolAndAdmin()
                        dismiss()
                    }
                    .disabled(schoolName.isEmpty || adminName.isEmpty || adminPassword.isEmpty)
                }
            }
        }
    }
    
    private func addSchoolAndAdmin() {
        let newSchool = School(context: viewContext)
        newSchool.id = UUID()
        newSchool.name = schoolName
        
        let newAdmin = User(context: viewContext)
        newAdmin.id = UUID()
        newAdmin.name = adminName
        newAdmin.role = UserRole.superAdmin.rawValue
        newAdmin.setPassword(adminPassword)
        newAdmin.school = newSchool
        
        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
    }
}


// MARK: - Super Admin Views
struct SuperAdminDashboard: View {
    @EnvironmentObject var viewModel: AppViewModel
    @State private var isEditingAccount = false

    var body: some View {
        if let currentUser = viewModel.currentUser, let school = currentUser.school {
            NavigationView {
                List {
                    Section(header: Text("Overview")) {
                        NavigationLink(destination: AnalyticsView(school: school)) {
                            Label("Teaching Effectiveness", systemImage: "chart.bar.xaxis")
                        }
                    }
                    
                    Section(header: Text("User Management")) {
                        NavigationLink(destination: UserManagementView(role: .assessor, school: school)) {
                            Label("Manage Assessors", systemImage: "person.2.fill")
                        }
                        NavigationLink(destination: UserManagementView(role: .teacher, school: school)) {
                            Label("Manage Teachers", systemImage: "graduationcap.fill")
                        }
                        NavigationLink(destination: BulkImportView(school: school)) {
                            Label("Bulk Import Users", systemImage: "person.3.sequence.fill")
                        }
                    }
                    
                    Section(header: Text("Account")) {
                        Button(action: { isEditingAccount = true }) {
                            Label("Manage Account", systemImage: "person.crop.circle")
                        }
                    }
                }
                .navigationTitle("Super Admin")
                .toolbar {
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Logout") { viewModel.logout() }
                    }
                }
                .sheet(isPresented: $isEditingAccount) {
                    if let user = viewModel.currentUser {
                        EditUserView(user: user)
                    }
                }
            }
        } else {
            Text("Error: No current user or school found.")
        }
    }
}

struct AnalyticsView: View {
    @FetchRequest var observations: FetchedResults<LessonObservation>

    init(school: School) {
        _observations = FetchRequest(
            sortDescriptors: [],
            predicate: NSPredicate(format: "teacher.school == %@", school)
        )
    }

    var body: some View {
        VStack {
            Text("Average Scores by Criterion").font(.headline).padding()
            EffectivenessChart(observations: Array(observations)).padding()
            Spacer()
        }
        .navigationTitle("Analytics")
    }
}

struct EffectivenessChart: View {
    let observations: [LessonObservation]

    var chartData: [CriterionAverage] {
        let allCriteria = observations.flatMap { $0.criteriaArray }
        let groupedCriteria = Dictionary(grouping: allCriteria, by: { $0.name ?? "Unknown" })
        
        return groupedCriteria.map { (name, criteria) in
            let averageScore = Double(criteria.map { $0.score }.reduce(0, +)) / Double(criteria.count)
            return CriterionAverage(name: name, averageScore: averageScore)
        }.sorted { $0.name < $1.name }
    }

    var body: some View {
        Chart(chartData) { data in
            BarMark(x: .value("Criterion", data.name), y: .value("Average Score", data.averageScore))
            .foregroundStyle(by: .value("Criterion", data.name))
        }
        .chartYScale(domain: 0...5)
        .chartXAxisLabel(position: .bottom, alignment: .center) { Text("Criterion") }
        .chartYAxisLabel { Text("Average Score") }
        .padding()
    }

    struct CriterionAverage: Identifiable {
        var id: String { name }
        let name: String
        let averageScore: Double
    }
}


struct UserManagementView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @State private var isAddingUser = false
    @State private var userToEdit: User?

    let role: UserRole
    let school: School
    
    @FetchRequest var users: FetchedResults<User>
    
    init(role: UserRole, school: School) {
        self.role = role
        self.school = school
        _users = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \User.name, ascending: true)],
            predicate: NSPredicate(format: "role == %@ AND school == %@", role.rawValue, school)
        )
    }
    
    var body: some View {
        List {
            ForEach(users) { user in
                HStack {
                    if user.roleEnum == .assessor {
                        NavigationLink(destination: AssessorDetailView(assessor: user)) {
                            UserRow(user: user)
                        }
                    } else {
                        UserRow(user: user)
                    }
                    Spacer()
                    Button(action: { userToEdit = user }) {
                        Image(systemName: "pencil")
                    }
                    .buttonStyle(.borderless)
                }
            }
            .onDelete(perform: deleteUsers)
        }
        .navigationTitle(role.rawValue + "s")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { isAddingUser = true }) { Image(systemName: "plus") }
            }
            ToolbarItem(placement: .navigationBarLeading) { EditButton() }
        }
        .sheet(isPresented: $isAddingUser) { AddUserView(role: role, school: school) }
        .sheet(item: $userToEdit) { user in
            EditUserView(user: user)
        }
    }
    
    private func deleteUsers(offsets: IndexSet) {
        withAnimation {
            offsets.map { users[$0] }.forEach(viewContext.delete)
            do {
                try viewContext.save()
            } catch {
                print("Error deleting user: \(error)")
            }
        }
    }
}

struct UserRow: View {
    let user: User
    var body: some View {
        VStack(alignment: .leading) {
            Text(user.name ?? "Unknown").font(.headline)
            Text(user.role ?? "Unknown").font(.subheadline).foregroundColor(.secondary)
        }
    }
}

struct AddUserView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    @State private var name: String = ""
    @State private var password = ""
    let role: UserRole
    let school: School
    
    var body: some View {
        NavigationView {
            Form {
                TextField("Full Name", text: $name)
                if role == .superAdmin {
                    SecureField("Password", text: $password)
                }
            }
            .navigationTitle("Add New \(role.rawValue)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        addUser()
                        dismiss()
                    }
                    .disabled(name.isEmpty || (role == .superAdmin && password.isEmpty))
                }
            }
        }
    }
    
    private func addUser() {
        let newUser = User(context: viewContext)
        newUser.id = UUID()
        newUser.name = name
        newUser.role = role.rawValue
        newUser.school = school
        
        if role == .superAdmin {
            newUser.setPassword(password)
        } else {
            newUser.forcePasswordChange = true
        }
        
        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
    }
}

struct EditUserView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    
    @ObservedObject var user: User
    @State private var name: String
    @State private var password = ""
    
    init(user: User) {
        self.user = user
        _name = State(initialValue: user.name ?? "")
    }
    
    var body: some View {
        NavigationView {
            Form {
                TextField("Full Name", text: $name)
                if user.roleEnum == .superAdmin || user.roleEnum == .appAdmin {
                    SecureField("New Password (optional)", text: $password)
                }
            }
            .navigationTitle("Edit \(user.role ?? "")")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveChanges()
                        dismiss()
                    }
                    .disabled(name.isEmpty)
                }
            }
        }
    }
    
    private func saveChanges() {
        user.name = name
        if !password.isEmpty {
            user.setPassword(password)
        }
        
        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error saving user: \(nsError), \(nsError.userInfo)")
        }
    }
}


struct AssessorDetailView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @State private var isLinkingTeacher = false
    @ObservedObject var assessor: User
    
    var body: some View {
        List {
            Section("Linked Teachers") {
                if assessor.teacherArray.isEmpty {
                    Text("No teachers linked yet.")
                } else {
                    ForEach(assessor.teacherArray) { teacher in Text(teacher.name ?? "") }
                }
            }
        }
        .navigationTitle(assessor.name ?? "")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Link Teacher") { isLinkingTeacher = true }
            }
        }
        .sheet(isPresented: $isLinkingTeacher) { LinkTeacherView(assessor: assessor) }
    }
}

struct LinkTeacherView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    
    @FetchRequest var allUsers: FetchedResults<User>
    
    @State private var selectedTeacher: User?
    @ObservedObject var assessor: User
    
    init(assessor: User) {
        self.assessor = assessor
        _allUsers = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \User.name, ascending: true)],
            predicate: NSPredicate(format: "school == %@", assessor.school!)
        )
    }
    
    var unlinkedTeachers: [User] {
        let allTeachers = allUsers.filter { $0.roleEnum == .teacher }
        let linkedTeachers = assessor.teacherArray
        return allTeachers.filter { !linkedTeachers.contains($0) }
    }
    
    var body: some View {
        NavigationView {
            Form {
                if unlinkedTeachers.isEmpty {
                    Text("No available teachers to link.")
                } else {
                    Picker("Select Teacher", selection: $selectedTeacher) {
                        ForEach(unlinkedTeachers, id: \.self) { teacher in Text(teacher.name ?? "").tag(teacher as User?) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
            }
            .navigationTitle("Link Teacher")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Link") {
                        if let teacher = selectedTeacher {
                            assessor.addToLinkedTeachers(teacher)
                            do {
                                try viewContext.save()
                            } catch {
                                print("Error linking teacher: \(error)")
                            }
                            dismiss()
                        }
                    }
                    .disabled(selectedTeacher == nil || unlinkedTeachers.isEmpty)
                }
            }
            .onAppear { selectedTeacher = unlinkedTeachers.first }
        }
    }
}


// MARK: - Assessor Views
struct AssessorDashboard: View {
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var currentAssessor: User
    
    var body: some View {
        NavigationView {
            List {
                Section(header: Text("My Teachers")) {
                    if currentAssessor.teacherArray.isEmpty {
                        Text("You have not been assigned any teachers.")
                    } else {
                        ForEach(currentAssessor.teacherArray) { teacher in
                            NavigationLink(destination: TeacherObservationListView(teacher: teacher, assessor: currentAssessor)) {
                                Text(teacher.name ?? "")
                            }
                        }
                    }
                }
            }
            .navigationTitle("Assessor Dashboard")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Logout") { viewModel.logout() } }
            }
        }
    }
}

struct TeacherObservationListView: View {
    let teacher: User
    let assessor: User
    @State private var isAddingObservation = false
    
    @FetchRequest var observations: FetchedResults<LessonObservation>

    init(teacher: User, assessor: User) {
        self.teacher = teacher
        self.assessor = assessor
        _observations = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \LessonObservation.date, ascending: false)],
            predicate: NSPredicate(format: "teacher == %@", teacher)
        )
    }

    var body: some View {
        List {
            ForEach(observations) { observation in
                NavigationLink(destination: ReportView(observation: observation)) {
                    VStack(alignment: .leading) {
                        Text("\(observation.subject ?? "") on \(observation.date?.formatted(date: .abbreviated, time: .omitted) ?? "")")
                        Text("Assessor: \(observation.assessor?.name ?? "N/A")")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
        }
        .navigationTitle("\(teacher.name ?? "")'s Reports")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(action: { isAddingObservation = true }) { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $isAddingObservation) { NewObservationView(teacher: teacher, assessor: assessor) }
    }
}

// MARK: - New Observation Form
struct NewObservationView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    
    let teacher: User
    let assessor: User
    
    @State private var subject: String = ""
    @State private var gradeLevel: String = ""
    @State private var criteria: [TempCriterion]
    @State private var overallFeedback: String = ""
    
    struct TempCriterion: Identifiable, Hashable {
        let id = UUID()
        var name: String
        var score: Int = 3
        var comments: String = ""
    }
    
    init(teacher: User, assessor: User) {
        self.teacher = teacher
        self.assessor = assessor
        let standardCriteriaNames = ["Classroom Management", "Student Engagement", "Lesson Pacing", "Content Delivery"]
        _criteria = State(initialValue: standardCriteriaNames.map { TempCriterion(name: $0) })
    }
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Lesson Details")) {
                    TextField("Subject Taught", text: $subject)
                    TextField("Class/Grade Taught", text: $gradeLevel)
                }
                
                Section(header: Text("Criteria Ratings")) {
                    ForEach($criteria) { $criterion in
                        VStack(alignment: .leading, spacing: 10) {
                            Text(criterion.name).font(.headline)
                            Stepper("Score: \(criterion.score)", value: $criterion.score, in: 1...5)
                            Text("Comments")
                            TextEditor(text: $criterion.comments)
                                .frame(height: 80)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color(.systemGray5), lineWidth: 1))
                        }
                        .padding(.vertical, 5)
                    }
                }
                
                Section(header: Text("Overall Feedback")) {
                    TextEditor(text: $overallFeedback).frame(height: 150)
                }
            }
            .navigationTitle("New Observation")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveObservation() }.disabled(subject.isEmpty || gradeLevel.isEmpty)
                }
            }
        }
    }
    
    private func saveObservation() {
        let newObservation = LessonObservation(context: viewContext)
        newObservation.id = UUID()
        newObservation.date = Date()
        newObservation.subject = subject
        newObservation.gradeLevel = gradeLevel
        newObservation.overallFeedback = overallFeedback
        newObservation.teacher = teacher
        newObservation.assessor = assessor
        
        for item in criteria {
            let newCriterion = LessonCriterion(context: viewContext)
            newCriterion.id = UUID()
            newCriterion.name = item.name
            newCriterion.score = Int16(item.score)
            newCriterion.comments = item.comments
            newObservation.addToObservationCriteria(newCriterion)
        }
        
        do {
            try viewContext.save()
            dismiss()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error saving observation: \(nsError), \(nsError.userInfo)")
        }
    }
}


// MARK: - Teacher Views
struct TeacherDashboard: View {
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var currentTeacher: User
    
    @FetchRequest var observations: FetchedResults<LessonObservation>

    init(currentTeacher: User) {
        self.currentTeacher = currentTeacher
        _observations = FetchRequest(
            sortDescriptors: [NSSortDescriptor(keyPath: \LessonObservation.date, ascending: false)],
            predicate: NSPredicate(format: "teacher == %@", currentTeacher)
        )
    }

    var body: some View {
        NavigationView {
            List(observations) { observation in
                NavigationLink(destination: ReportView(observation: observation)) {
                    VStack(alignment: .leading) {
                        Text("Report from \(observation.date?.formatted(date: .abbreviated, time: .omitted) ?? "")")
                        Text("\(observation.subject ?? "") - \(observation.gradeLevel ?? "")")
                            .font(.caption).foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle("My Observation Reports")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Logout") { viewModel.logout() } }
            }
        }
    }
}


// MARK: - Shared Views & Components
struct ActivityViewController: UIViewControllerRepresentable {
    var activityItems: [Any]
    var applicationActivities: [UIActivity]? = nil

    func makeUIViewController(context: Context) -> UIActivityViewController {
        return UIActivityViewController(activityItems: activityItems, applicationActivities: applicationActivities)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}


struct ReportView: View {
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var observation: LessonObservation
    @State private var isSharing = false

    private var reportText: String {
        let teacherName = observation.teacher?.name ?? "N/A"
        let assessorName = observation.assessor?.name ?? "N/A"
        let dateString = observation.date?.formatted(date: .long, time: .shortened) ?? ""
        
        var report = """
        Lesson Observation Report
        -------------------------
        Teacher: \(teacherName)
        Assessor: \(assessorName)
        Date: \(dateString)
        Subject: \(observation.subject ?? "")
        Class: \(observation.gradeLevel ?? "")
        
        Overall Feedback:
        \(observation.overallFeedback ?? "")
        
        -------------------------
        Criteria Breakdown:
        
        """
        
        for criterion in observation.criteriaArray {
            report += """
            - \(criterion.name ?? "")
              Score: \(criterion.score)/5
              Comments: \(criterion.comments ?? "")
            
            """
        }
        
        return report
    }

    var body: some View {
        List {
            Section(header: Text("Details")) {
                Text("Teacher: \(observation.teacher?.name ?? "N/A")")
                Text("Assessor: \(observation.assessor?.name ?? "N/A")")
                Text("Date: \(observation.date?.formatted(date: .long, time: .shortened) ?? "")")
                Text("Subject: \(observation.subject ?? "")")
                Text("Class: \(observation.gradeLevel ?? "")")
            }
            
            Section(header: Text("Overall Feedback")) {
                Text(observation.overallFeedback ?? "")
            }

            Section(header: Text("Criteria Breakdown")) {
                ForEach(observation.criteriaArray) { criterion in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(criterion.name ?? "").font(.headline)
                            Spacer()
                            Text("Score: \(criterion.score)/5")
                        }
                        Text(criterion.comments ?? "").font(.body).foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("Observation Report")
        .toolbar {
            if viewModel.currentUser?.roleEnum == .assessor {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(action: { isSharing = true }) { Image(systemName: "square.and.arrow.up") }
                }
            }
        }
        .sheet(isPresented: $isSharing) {
            ActivityViewController(activityItems: [reportText])
        }
    }
}

struct ForcePasswordChangeView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject var viewModel: AppViewModel
    @ObservedObject var user: User
    
    @State private var newPassword = ""
    @State private var confirmPassword = ""
    @State private var errorMessage: String?
    
    var body: some View {
        NavigationView {
            ZStack {
                LinearGradient(gradient: Gradient(colors: [Color.blue.opacity(0.4), Color.purple.opacity(0.4)]), startPoint: .topLeading, endPoint: .bottomTrailing)
                    .ignoresSafeArea()
                
                VStack(spacing: 20) {
                    Text("Create New Password")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                        .foregroundColor(.white)
                    
                    VStack {
                        SecureField("New Password", text: $newPassword)
                            .textFieldStyle(.roundedBorder)
                        SecureField("Confirm Password", text: $confirmPassword)
                            .textFieldStyle(.roundedBorder)
                    }
                    .modifier(GlassmorphicViewModifier())
                    
                    if let errorMessage = errorMessage {
                        Text(errorMessage)
                            .foregroundColor(.red)
                            .padding()
                            .background(.white.opacity(0.8))
                            .cornerRadius(10)
                    }
                    
                    Button(action: setPassword) {
                        Text("Save Password")
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.blue)
                            .foregroundColor(.white)
                            .cornerRadius(10)
                            .shadow(radius: 5)
                    }
                    .disabled(newPassword.isEmpty || newPassword != confirmPassword)
                    .padding(.horizontal)
                }
                .padding()
            }
            .navigationBarHidden(true)
        }
    }
    
    private func setPassword() {
        guard !newPassword.isEmpty, newPassword == confirmPassword else {
            errorMessage = "Passwords do not match."
            return
        }
        
        user.setPassword(newPassword)
        
        do {
            try viewContext.save()
            // Force a refresh of the currentUser object in the viewModel
            viewModel.login(user: user)
        } catch {
            errorMessage = "Failed to save password. Please try again."
        }
    }
}

struct BulkImportView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) var dismiss
    let school: School
    
    @State private var usersText: String = ""
    @State private var linksText: String = ""
    @State private var importMessage: String?
    
    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Step 1: Create Users"), footer: Text("Format: Role, User Name (e.g., Assessor, Dr. Evans)")) {
                    TextEditor(text: $usersText)
                        .frame(height: 150)
                }
                
                Section(header: Text("Step 2: Link Users"), footer: Text("Format: Link, Assessor Name, Teacher Name (e.g., Link, Dr. Evans, Mr. Jones)")) {
                    TextEditor(text: $linksText)
                        .frame(height: 150)
                }
                
                if let message = importMessage {
                    Section {
                        Text(message)
                    }
                }
            }
            .navigationTitle("Bulk Import")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        processBulkImport()
                    }
                }
            }
        }
    }
    
    private func processBulkImport() {
        var usersCreated = 0
        var linksCreated = 0
        
        // Process users
        let userLines = usersText.split(whereSeparator: \.isNewline)
        for line in userLines {
            let components = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard components.count == 2 else { continue }
            
            let roleString = components[0]
            let name = components[1]
            
            if let role = UserRole(rawValue: roleString), (role == .assessor || role == .teacher) {
                let newUser = User(context: viewContext)
                newUser.id = UUID()
                newUser.name = name
                newUser.role = role.rawValue
                newUser.school = school
                newUser.forcePasswordChange = true
                usersCreated += 1
            }
        }
        
        // Process links
        let linkLines = linksText.split(whereSeparator: \.isNewline)
        for line in linkLines {
            let components = line.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard components.count == 3, components[0].lowercased() == "link" else { continue }
            
            let assessorName = components[1]
            let teacherName = components[2]
            
            let assessorFetch: NSFetchRequest<User> = User.fetchRequest()
            assessorFetch.predicate = NSPredicate(format: "name == %@ AND role == %@ AND school == %@", assessorName, UserRole.assessor.rawValue, school)
            
            let teacherFetch: NSFetchRequest<User> = User.fetchRequest()
            teacherFetch.predicate = NSPredicate(format: "name == %@ AND role == %@ AND school == %@", teacherName, UserRole.teacher.rawValue, school)
            
            do {
                let assessors = try viewContext.fetch(assessorFetch)
                let teachers = try viewContext.fetch(teacherFetch)
                
                if let assessor = assessors.first, let teacher = teachers.first {
                    assessor.addToLinkedTeachers(teacher)
                    linksCreated += 1
                }
            } catch {
                print("Error fetching users for linking: \(error)")
            }
        }
        
        do {
            try viewContext.save()
            importMessage = "Successfully created \(usersCreated) users and \(linksCreated) links."
        } catch {
            importMessage = "An error occurred during the import."
        }
    }
}


// MARK: - Preview Provider
struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        let viewModel = AppViewModel()
        let context = PersistenceController.preview.container.viewContext
        let fetchRequest: NSFetchRequest<User> = User.fetchRequest()
        fetchRequest.predicate = NSPredicate(format: "role == %@", UserRole.appAdmin.rawValue)
        let previewAdmin = try? context.fetch(fetchRequest).first
        viewModel.currentUser = previewAdmin
        
        return ContentView()
            .environment(\.managedObjectContext, context)
            .environmentObject(viewModel)
    }
}
