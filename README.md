# sanalto

This folder contains helper commands and Kubernetes manifests used when working with the `sanalto` artifacts and deployments.


```bash
gcloud artifacts repositories update "$REPO" \
  --project="$PROJECT" --location="$REGION" \
  --alternative-hostname="$HOST" --alternative-hostname-path-prefix="$PREFIX"
```

- Pulls a package from the alternative hostname:

```bash
docker pull "$HOST/$PREFIX/$PKG"
```

