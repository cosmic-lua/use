# clipboard as files

The file /dev/snarf is the clipboard of your computer. What you copy in any program is there, and what you write there can be pasted in any program. The name is that of the clipboard in Plan 9.

```sh
cat /dev/snarf                     # prints what you copied
wc -l plan.md > /dev/snarf         # copies the output of a command
sort /dev/snarf > sorted.txt
```

## text with a format, and images

One copy can have several forms of the same thing. If you copy words from a page of the web, the clipboard has them as plain text and as HTML. The program where you paste takes the form that it likes best. The folder /mnt/snarf has all forms, and the path of each one is its type:

```sh
cd /mnt/snarf
cat index                          # the types that the clipboard has now, as lines of JSON
cat text/html
cp image/png ~/shot.png
cp ~/shot.png image/png            # copies an image
```

- `text/plain`, `text/html` and `image/png` work everywhere. A listing always shows these three, and `index` says which ones are there. The apps for the Mac and the iPhone take other types too, such as `text/csv`. A browser can refuse them, or keep them for other pages.
- A write to one form is a new copy with that form alone.
- `all` has the whole copy as one JSON object. Write to it to copy several forms at once. A program for plain text cannot paste HTML, so give both:

  ```sh
  echo '{"text/plain": "two cups", "text/html": "<b>two</b> cups"}' > /mnt/snarf/all
  ```

  Bytes that are not text are `{"base64": "…"}`.
- Another kind of image, such as `image/jpeg`, is copied as PNG. An image or a formatted text that a program of your computer copied in a form of its own is there as PNG or HTML.
- Files that you copied in the Finder are not there. Paste them in a window.

## the history

The folder also has the history of this machine: what you copied, cut or pasted in its windows, and what its programs copied. What you copied in another program is only there if you pasted it here. What you only pasted here is deleted after one day, because it can be a password. All other copies stay until you delete them. The app for the Mac also leaves out what a password manager marked as secret, but not all of them do that. A page in a browser cannot see this mark. What you copy in a window is kept as plain text. A form of more than 44 MiB is not kept, and the apps for the Mac and the iPhone leave out the fields of one line, such as those of a form.

```sh
cd /mnt/snarf
tail -n 5 log                      # the last copies, as lines of JSON with their ids
grep -i invoice log
cat k3x9a7bq/text/plain            # one copy, by its id
cat k3x9a7bq/all > all             # copies it again
rm -r k3x9a7bq                     # deletes it from the history
head -n 1 event                    # waits for the next copy
```

The folder of a copy has the same files as the clipboard, but only to read. The same content is in the history once. If you copy it again, it moves to the end of the log and keeps its id. A window can show `log` and the texts of a copy.

Every program and every agent in this machine can read and write the clipboard, and read the history. The answer to a hidden question, such as a key, is not kept. Your browser can ask you first, or want a press: then a button at the top right of the page says so. A window cannot show the clipboard itself, so use it with a command.

[All parts of the guide](~/home.md)
