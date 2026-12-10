/// The question every answer replies to: one file, used by Compose and by `docker run`.
let question = """
I keep one env file for Compose (`env_file: app.env`) and also pass it to `docker run --env-file app.env api`. \
Here it is:

```env
export DB_HOST=db
DB_PASS="pa$$word" # rotated monthly
GREETING='hello ${USER}'
```

Why does the app see different values depending on how I start it?
"""

let answers: [(title: String, text: String)] = [
    ("Answer 1 (wrong)", """
    Both commands read the file the same way as Compose, so it doesn't matter how you start the container. \
    `docker run --env-file` strips the quotes and drops the ` # rotated monthly` comment, so `DB_PASS` is \
    `pa$word` there too. Single quotes still expand variables, so `GREETING` becomes `hello rajat`.
    """),
    ("Answer 2 (rewrite)", """
    They use two different parsers. Compose removes the quotes, treats ` # rotated monthly` as a comment and \
    reads `$$` as one `$`, so with Compose `DB_PASS` is `pa$word`. Single quotes keep `${USER}` as text, so \
    `GREETING` is `hello ${USER}`. `docker run --env-file` refuses the file outright because of the `export` \
    prefix ("variable 'export DB_HOST' contains whitespaces"). Without that line, `DB_PASS` would be \
    `"pa$$word" # rotated monthly` there: the CLI keeps quotes, comments and both dollar signs.
    """),
    ("Answer 3 (a file for docker run)", """
    For `docker run --env-file`, write the values bare:

    ```env
    DB_HOST=db
    DB_PASS="pa$word"
    # rotated monthly
    GREETING=hello
    ```
    """)
]
