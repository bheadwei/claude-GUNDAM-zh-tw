from db import get_db
from fastapi import Body, Depends, FastAPI, Query

app = FastAPI()


@app.get("/items")
def items(db=Depends(get_db), q: str = Query(None), payload: dict = Body({})):
    return db, q, payload
