

kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts \
-f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml

sleep 80s

kubectl get pods -n argocd

kubectl get svc -n argocd

kubectl patch svc argocd-server -n argocd \
-p '{"spec":{"type":"NodePort"}}'

kubectl get svc argocd-server -n argocd

kubectl get secret argocd-initial-admin-secret \
-n argocd \
-o jsonpath="{.data.password}" | base64 -d

kubectl port-forward svc/argocd-server -n argocd 8080:443
