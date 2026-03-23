from fastapi import FastAPI
from pydantic import BaseModel
from nltk.tokenize import word_tokenize
from nltk.stem import WordNetLemmatizer
import nltk
import uvicorn
import os
import shutil
from fastapi import File, UploadFile, HTTPException
from faster_whisper import WhisperModel
import google.generativeai as genai
from dotenv import load_dotenv

load_dotenv()

# Gemini API Setup
GEMINI_API_KEY = os.getenv("GEMINI_API_KEY")
if GEMINI_API_KEY:
    genai.configure(api_key=GEMINI_API_KEY)
else:
    print("WARNING: GEMINI_API_KEY not found. /correct endpoint will fail.")

# Initialize Whisper model
print("Loading Whisper model...")
# Using 'base' model as in the reference, can be changed to 'small' or 'medium'
whisper_model = WhisperModel("base", device="cpu", compute_type="int8")
print("Whisper model loaded!")

nltk.download('punkt')
nltk.download('punkt_tab')
nltk.download('averaged_perceptron_tagger')
nltk.download('averaged_perceptron_tagger_eng')
nltk.download('wordnet')

class Item(BaseModel):
    sentence: str

app = FastAPI()

@app.get("/")
def root():
    return {"message": "Sign Language API"}

@app.post("/a2sl")
def a2sl(item: Item):
    text = item.sentence.lower()
    words = word_tokenize(text)
    tagged = nltk.pos_tag(words)

    tense = {
        "future": len([w for w in tagged if w[1] == "MD"]),
        "present": len([w for w in tagged if w[1] in ["VBP","VBZ","VBG"]]),
        "past": len([w for w in tagged if w[1] in ["VBD","VBN"]]),
        "present_continuous": len([w for w in tagged if w[1] == "VBG"])
    }

    stop_words = {"is","am","are","was","were","the","a","an","to","of","and","or","but","i"}

    lr = WordNetLemmatizer()
    filtered = [lr.lemmatize(w) for w,p in tagged if w not in stop_words]

    probable_tense = max(tense, key=tense.get)

    if probable_tense == "past":
        filtered = ["before"] + filtered
    elif probable_tense == "future":
        filtered = ["will"] + filtered
    elif probable_tense == "present_continuous":
        filtered = ["now"] + filtered

    assets_path = os.path.join(os.path.dirname(__file__), "..", "flutter", "assets")
    available_files = {f.lower(): f for f in os.listdir(assets_path) if f.endswith(".mp4")}

    videos = [str(i) for i in range(10)] + list("abcdefghijklmnopqrstuvwxyz") + [
        "hello","how","are","you","before","will","now"
    ]
    
    sequence = []
    for w in filtered:
        target = f"{w}.mp4".lower()
        if target in available_files:
            sequence.append(available_files[target])
        else:
            for c in w:
                target_c = f"{c}.mp4".lower()
                if target_c in available_files:
                    sequence.append(available_files[target_c])

    return {
        "video_sequence": sequence,
        "normalized_words": filtered,
        "gloss_sentence": " ".join(filtered)
    }

@app.post("/transcribe")
async def transcribe_audio(file: UploadFile = File(...)):
    TEMP_DIR = "temp_uploads"
    os.makedirs(TEMP_DIR, exist_ok=True)
    file_path = os.path.join(TEMP_DIR, file.filename)
    
    try:
        with open(file_path, "wb") as buffer:
            shutil.copyfileobj(file.file, buffer)
        
        segments, info = whisper_model.transcribe(file_path, beam_size=5)
        transcription_text = "".join([segment.text for segment in segments])
        
        return {"raw_text": transcription_text.strip()}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
    finally:
        if os.path.exists(file_path):
            os.remove(file_path)

class CorrectionRequest(BaseModel):
    text: str

@app.post("/correct")
def correct_text(req: CorrectionRequest):
    if not GEMINI_API_KEY:
         raise HTTPException(status_code=500, detail="Gemini API Key not configured")

    raw_text = req.text
    if not raw_text:
        return {"corrected_text": ""}

    try:
        model = genai.GenerativeModel('gemini-2.5-flash')
        system_instruction = """
        You are an expert Proofreader and Text Refinement Engine. Your sole task is to take the provided raw transcript, which may contain errors, poor punctuation, and run-on sentences, and polish it into a clean, highly readable, and professional final version. You must correct all misrecognized words, ensure proper grammar, normalize spelling, and add correct sentence capitalization and punctuation. Do NOT summarize or change the meaning. Only output the final, corrected text.
        """
        response = model.generate_content(
            f"{system_instruction}\n\nRaw Transcript:\n{raw_text}"
        )
        return {"corrected_text": response.text}
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

if __name__ == "__main__":
    uvicorn.run(app, host="127.0.0.1", port=8001)
