# Step Challenge App

A Flutter application that allows users to join step challenges, compete with others, and track their progress. The app includes Google authentication, challenge management, and real-time leaderboards.

## Features

- **Google Authentication**: Users can sign in using their Google accounts
- **Challenge Management**: Admins can create challenges with start/end dates and target steps
- **User Dashboard**: Users can view their stats, joined challenges, and add steps
- **Challenge Leaderboards**: Real-time ranking of participants in each challenge
- **Admin Features**: Admins can create and manage challenges

## Prerequisites

- Flutter SDK (3.8.1 or higher)
- Dart SDK
- Firebase project
- Google Cloud Console project (for Google Sign-In)

## Setup Instructions

### 1. Firebase Setup

1. Create a new Firebase project at [Firebase Console](https://console.firebase.google.com/)
2. Enable Authentication and Firestore Database
3. Configure Google Sign-In in Authentication > Sign-in method
4. Set up Firestore Database with the following collections:
   - `users` - User profiles and step data
   - `challenges` - Challenge information and participants

### 2. Google Cloud Console Setup

1. Go to [Google Cloud Console](https://console.cloud.google.com/)
2. Create a new project or select your Firebase project
3. Enable the Google+ API
4. Create OAuth 2.0 credentials for your app

### 3. Firebase Configuration

1. Install FlutterFire CLI:
   ```bash
   dart pub global activate flutterfire_cli
   ```

2. Configure Firebase for your app:
   ```bash
   flutterfire configure
   ```

3. Update the `lib/firebase_options.dart` file with your Firebase configuration

### 4. Android Configuration

1. Add your SHA-1 fingerprint to Firebase project settings
2. Download `google-services.json` and place it in `android/app/`
3. Update `android/app/build.gradle.kts` to include Google services plugin

### 5. iOS Configuration

1. Add your bundle identifier to Firebase project settings
2. Download `GoogleService-Info.plist` and add it to your iOS project
3. Update iOS project settings for Google Sign-In

### 6. Install Dependencies

```bash
flutter pub get
```

### 7. Run the App

```bash
flutter run
```

## Project Structure

```
lib/
├── models/
│   ├── user_model.dart          # User data model
│   └── challenge_model.dart     # Challenge data model
├── providers/
│   ├── auth_provider.dart       # Authentication state management
│   └── challenge_provider.dart  # Challenge state management
├── screens/
│   ├── login_screen.dart        # Google Sign-In screen
│   ├── user_dashboard_screen.dart # Main user dashboard
│   ├── challenge_leaderboard_screen.dart # Challenge leaderboard
│   └── create_challenge_screen.dart # Admin challenge creation
├── services/
│   ├── auth_service.dart        # Firebase authentication service
│   └── challenge_service.dart   # Challenge management service
├── firebase_options.dart        # Firebase configuration
└── main.dart                    # App entry point
```

## Usage

### For Users

1. **Sign In**: Use Google Sign-In to authenticate
2. **View Dashboard**: See your stats and joined challenges
3. **Add Steps**: Manually add your daily step count
4. **Join Challenges**: Browse and join available challenges
5. **View Leaderboards**: Check your ranking in challenges

### For Admins

1. **Make Admin**: Use the "Make Admin" option in the menu (for testing)
2. **Create Challenges**: Use the floating action button to create new challenges
3. **Manage Challenges**: View and manage existing challenges

## Database Schema

### Users Collection
```json
{
  "id": "user_id",
  "email": "user@example.com",
  "displayName": "User Name",
  "photoURL": "https://...",
  "isAdmin": false,
  "createdAt": "timestamp",
  "totalSteps": 0,
  "joinedChallenges": ["challenge_id1", "challenge_id2"]
}
```

### Challenges Collection
```json
{
  "id": "challenge_id",
  "title": "Challenge Title",
  "description": "Challenge Description",
  "startDate": "timestamp",
  "endDate": "timestamp",
  "targetSteps": 10000,
  "createdBy": "user_id",
  "createdAt": "timestamp",
  "participants": ["user_id1", "user_id2"],
  "isActive": true
}
```

## Security Rules

Set up Firestore security rules to ensure data protection:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    // Users can read/write their own data
    match /users/{userId} {
      allow read, write: if request.auth != null && request.auth.uid == userId;
    }
    
    // Anyone can read challenges, only admins can write
    match /challenges/{challengeId} {
      allow read: if request.auth != null;
      allow write: if request.auth != null && 
        get(/databases/$(database)/documents/users/$(request.auth.uid)).data.isAdmin == true;
    }
  }
}
```

## Troubleshooting

### Common Issues

1. **Google Sign-In not working**: Ensure SHA-1 fingerprint is added to Firebase
2. **Firestore permission errors**: Check security rules configuration
3. **Build errors**: Make sure all dependencies are properly installed

### Getting Help

- Check Flutter documentation: https://docs.flutter.dev/
- Firebase documentation: https://firebase.google.com/docs
- Google Sign-In documentation: https://developers.google.com/identity/sign-in

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests if applicable
5. Submit a pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.
