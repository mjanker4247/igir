# Troubleshooting

See the sibling page about [logging](logging.md) for more information to help troubleshoot issues.

## Out of memory

If Igir is killed while processing very large DAT packs or ROM collections, process the collection in batches. Be careful when using the [`igir clean` command](../commands.md). If you don't need every DAT from a pack, reduce the DATs with the [`--dat-*-regex` options](../dats/processing.md#dat-filtering):

```shell
igir [commands..] --dat "*.dat" --dat-name-regex "/nintendo/i"
```

You can also lower concurrency with `--reader-threads`, `--writer-threads`, and `--dat-threads`.
