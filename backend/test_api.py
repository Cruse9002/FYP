import requests

API_URL = "http://127.0.0.1:8001"

def test_root():
    response = requests.get(f"{API_URL}/")
    print(f"Root: {response.json()}")

def test_a2sl():
    response = requests.post(f"{API_URL}/a2sl", json={"sentence": "Hello how are you"})
    print(f"A2SL: {response.json()}")

def test_transcribe():
    # You need a sample audio file named 'test_audio.wav' in the same directory
    try:
        with open("test_audio.wav", "rb") as f:
            response = requests.post(f"{API_URL}/transcribe", files={"file": f})
        print(f"Transcribe: {response.json()}")
    except FileNotFoundError:
        print("Skipping transcribe test: 'test_audio.wav' not found.")

def test_correct():
    response = requests.post(f"{API_URL}/correct", json={"text": "i is going to the store"})
    print(f"Correct: {response.json()}")

if __name__ == "__main__":
    test_root()
    test_a2sl()
    test_transcribe()
    test_correct()
