# HireLens Frontend (Flutter)

AI-powered recruitment and interview screening mobile application.

## Project Structure

```
lib/
├── main.dart                    # App entry point
├── models/                      # Data models
│   ├── user.dart               # User model
│   ├── job.dart                # Job model
│   ├── interview.dart          # Interview & Question models
│   └── index.dart              # Exports
├── services/                    # Network & external services
│   └── network_client.dart      # HTTP client
├── providers/                   # State management (Provider)
│   ├── user_provider.dart       # User state
│   ├── job_provider.dart        # Job state
│   ├── interview_provider.dart  # Interview state
│   └── index.dart               # Exports
└── screens/                     # UI screens
    ├── login_screen.dart        # Login/Register
    ├── home_screen.dart         # Main dashboard
    ├── interview_screen.dart    # Interview flow
    └── index.dart               # Exports
```

## Setup

### 1. Install Flutter

Follow [Flutter installation guide](https://flutter.dev/docs/get-started/install)

### 2. Install Dependencies

```bash
flutter pub get
```

### 3. Configure Backend URL

Edit `lib/services/network_client.dart`:

```dart
static const String baseUrl = 'http://your-backend-url/api';
```

### 4. Run Application

```bash
flutter run
```

## Features

### User Management

- **Register** as employer or candidate
- **Login** using email
- **Upload Resume** (candidates)

### Job Management (Employers)

- Create job postings
- Define evaluation rubric
- View candidate interviews

### Interview (Candidates)

- Browse available jobs
- Start interview
- Answer adaptive questions
- Submit for evaluation

## Architecture

### Models (`lib/models/`)

- **User:** Name, email, role, resume path
- **Job:** Title, description, rubric criteria
- **Interview:** Conversation history, evaluation, score, status
- **Question:** Interview question with difficulty

### Network Client (`lib/services/network_client.dart`)

Simple HTTP wrapper:

- `get(endpoint)` - GET request
- `post(endpoint, body)` - POST request
- `patch(endpoint, body)` - PATCH request
- `uploadFile(endpoint, path, fieldName)` - Multipart upload

### Providers (`lib/providers/`)

State management using Provider:

- **UserProvider** - Authentication & user data
- **JobProvider** - Job listings
- **InterviewProvider** - Interview flow

### Screens (`lib/screens/`)

- **LoginScreen** - Register/Login
- **HomeScreen** - Dashboard (candidate/employer views)
- **InterviewScreen** - Question answering

## API Endpoints Used

### Users

- `POST /api/users/register` - Register
- `GET /api/users/{email}` - Get user
- `POST /api/users/{id}/resume` - Upload resume

### Jobs

- `GET /api/jobs` - List active jobs
- `GET /api/jobs/employer/{id}` - Get employer jobs
- `POST /api/jobs` - Create job

### Interviews

- `POST /api/interviews` - Start interview
- `GET /api/interviews/{id}` - Get interview
- `POST /api/interviews/{id}/next-question` - Next question
- `POST /api/interviews/{id}/answer` - Submit answer
- `POST /api/interviews/{id}/submit` - Submit interview
- `GET /api/interviews/job/{id}/ranked` - Ranked candidates

## State Management

Using Provider pattern:

```dart
// Listen to user state
Consumer<UserProvider>(
  builder: (context, userProvider, _) {
    return Text(userProvider.currentUser?.name ?? 'Guest');
  },
)

// Update state
context.read<UserProvider>().registerUser(...)

// Access multiple providers
Consumer2<UserProvider, JobProvider>(
  builder: (context, user, jobs, _) { ... }
)
```

## Error Handling

All providers expose:

- `isLoading` - Loading state
- `error` - Error message
- `clearError()` - Clear error

## Notes

- No authentication headers (trust backend)
- Polling pattern for interview scoring (frontend checks status)
- Simple UI without complex animations
- Uses Material Design 3

## Dependencies

- `http: ^1.1.0` - HTTP client
- `provider: ^6.1.0` - State management
- `intl: ^0.19.0` - Internationalization
- `cupertino_icons: ^1.0.2` - iOS icons
