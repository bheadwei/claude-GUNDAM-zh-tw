def run(job):
    try:
        job()
    except Exception:
        pass
