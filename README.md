# SignMate Final Year Project

This project consists of two main components:
1. **Python Backend**: A FastAPI server that processes text into sign language video sequences.
2. **Flutter Frontend**: A mobile application that displays the sign language videos.

## Prerequisites

- **Python 3.10+**
- **Flutter SDK**
- An Android Emulator, iOS Simulator, or a physical device.

---

## Step 1: Set up the Backend

1. Open your terminal and navigate to the `backend` folder:
   ```bash
   cd backend
   ```
2. Install the necessary Python packages:
   ```bash
   pip install fastapi uvicorn nltk pydantic
   ```
3. Run the backend server:
   ```bash
   python main.py
   ```
   The server will start at `http://127.0.0.1:8001`.

---

## Step 2: Set up the Frontend (Flutter)

### Important: Asset Configuration
The Flutter application expects the video assets to be inside its own directory. 
1. Move the `assets` folder from the root of the project into the `flutter` folder.
   - **From:** `FYP/assets`
   - **To:** `FYP/flutter/assets`

### Running the App
1. Navigate to the `flutter` folder:
   ```bash
   cd flutter
   ```
2. Fetch the Flutter dependencies:
   ```bash
   flutter pub get
   ```
3. Run the application:
   ```bash
   flutter run
   ```

---

## Troubleshooting

- **Backend Connection**: If you are running on a real Android device, change `127.0.0.1` in `lib/sign_language_screen.dart` to your computer's local IP address (e.g., `192.168.x.x`).
- **NLTK Data**: The first time you run the backend, it will download necessary NLTK data. Ensure you have an active internet connection.
- **Assets Not Found**: Ensure the `assets` folder is correctly placed inside the `flutter` directory and that the filenames match (case-sensitivity may vary by platform).
