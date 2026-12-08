# Scripts and links that must not run

<script>document.title = "ran"</script>

<img src="missing.png" onerror="document.title = 'ran'">

<iframe src="https://example.com"></iframe>

<form name="getElementById"><input name="querySelector"></form>

<img name="createElement" src="data:image/png;base64,iVBORw0KGgo=">

[a javascript link](javascript:alert(1))

[a data link](data:text/html,<script>alert(1)</script>)

[a relative link](notes/other.md) and [an anchor](#scripts-and-links-that-must-not-run)

![an image](images/photo%201.png "A title")

<a href="javascript:alert(1)">raw anchor</a>

<style>body { display: none }</style>

<object data="file.swf"></object>
