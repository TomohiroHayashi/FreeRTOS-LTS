# LMSC Tools のビルド時間比較を self-hosted runner で動かす手順

ワークフロー [`iar-lmsc-compare.yml`](../.github/workflows/iar-lmsc-compare.yml) を、自分の Ubuntu 26.04 マシンで動かすための手順です。

## なぜ self-hosted runner を使うのか

GitHub-hosted runner はジョブごとに新しい VM を割り当てます。このワークフローは LMSC Tools のバージョンごとにジョブを分けているので、バージョンごとに別の VM（別の CPU）で測ることになります。ビルドに数秒しかかからないため、VM の違いによる差がバージョン間の差と区別できません。

self-hosted runner なら、4 つのバージョンすべてを同じマシンで測れます。

## 先に知っておくこと

### 公開リポジトリでは、外部の PR コードが自分のマシンで動く

このリポジトリは公開（PUBLIC）です。self-hosted runner が PR のコードを実行できる設定のままだと、外部の人が出した PR のコードが、このマシンで動いてしまいます。次の 3 つを守ってください。

- **専用マシンを使う。** 社内ネットワークの機密にアクセスできるマシンや、普段使いのマシンには入れません。
- **実行ユーザーを分ける。** root や自分のユーザーではなく専用ユーザーで動かします。
- **Fork PR の承認を必須にする。** GitHub のリポジトリで、Settings、Actions、General、Fork pull request workflows の順に開き、「Require approval for all outside collaborators」を選びます。

このワークフローは self-hosted を `workflow_dispatch`（手動実行）で `runner = self-hosted` を選んだときだけ使います。PR で自動実行されるときは、常に GitHub-hosted runner を使います。

### ホストが Ubuntu 26.04 でも、ビルドは Ubuntu 24.04 の中で動く

ジョブはコンテナ `ghcr.io/iarsystems/arm` の中で動きます。このイメージの OS は Ubuntu 24.04 です。ホストを Ubuntu 26.04 にしても、コンパイラと LMSC Tools が動く OS は 24.04 のままで、変わるのはカーネルと CPU です。

Ubuntu 26.04 そのものでビルドするには、コンテナを使わず、コンパイラ（IAR Build Tools for Arm）と LMSC Tools をホストに直接入れる必要があります。その場合、LMSC Tools のサポート OS に注意してください。リリースノートで確認できた範囲では、次のとおりです。

| LMSC Tools | サポートする Ubuntu |
|---|---|
| 1.13 | 22.04、24.04 |
| 1.16 | 22.04、24.04、26.04 |

1.14 と 1.15 は確認していません。このワークフローはホストへ直接入れる方式には対応していません。

## 必要なもの

- Ubuntu 26.04（x86_64）のマシン。計測中はほかの処理を動かさないでください。
- 外向きの HTTPS 通信。接続先は `github.com`、`ghcr.io`、`updates.iar.com`、IAR のクラウドライセンスのサーバーです。
- リポジトリの管理者権限。runner の登録に使います。
- リポジトリのシークレット `IAR_LMS_BEARER_TOKEN`（GitHub-hosted runner で使っているものと同じです）。

## 手順

この手順は Ubuntu 26.04 のマシンでは未検証です。途中でエラーが出たら、「うまくいかないとき」を見てください。

### 1. 必要なパッケージを入れる

```bash
sudo apt update
sudo apt install -y git curl ca-certificates jq
```

### 2. Docker Engine を入れる

Docker の公式手順 <https://docs.docker.com/engine/install/ubuntu/> に従って、Docker Engine を入れます。入れたら、動作を確認します。

```bash
sudo docker run --rm hello-world
```

### 3. runner 用のユーザーを作る

```bash
sudo adduser --disabled-password --gecos "" actions-runner
sudo usermod -aG docker actions-runner
```

このユーザーのホームディレクトリ（`/home/actions-runner`）は、ほかのユーザーから入れない権限で作られます。普段のユーザーで `cd /home/actions-runner/...` を実行すると `Permission denied` になります。手順 6 以降で runner のディレクトリを操作するときは、先に `sudo -s` で root のシェルに入り、そこで `cd` してください。

### 4. runner をダウンロードする

1. GitHub でこのリポジトリを開き、Settings、Actions、Runners、New self-hosted runner の順に開きます。
2. OS に Linux、Architecture に x64 を選びます。
3. 画面に表示された `Download` のコマンドを、`actions-runner` ユーザーで実行します。

```bash
sudo -iu actions-runner
mkdir actions-runner && cd actions-runner
# 以降は、画面に表示された curl と tar のコマンドを実行します
```

### 5. runner を登録する

画面の `Configure` に表示されるトークンを使います。トークンは有効期間が短いので、表示したらすぐに実行してください。ラベルには `lmsc-bench` を付けます。ワークフローは `self-hosted`、`linux`、`lmsc-bench` の 3 つがすべて付いた runner を探します。

```bash
./config.sh --unattended \
  --url https://github.com/TomohiroHayashi/FreeRTOS-LTS \
  --token <画面に表示されたトークン> \
  --name ubuntu26-lmsc-bench \
  --labels lmsc-bench
```

### 6. runner の依存パッケージを入れる

```bash
exit    # actions-runner ユーザーから、管理者権限のあるユーザーに戻ります
sudo -s
cd /home/actions-runner/actions-runner
./bin/installdependencies.sh
exit    # root のシェルを出ます
```

Ubuntu 26.04 に未対応のメッセージが出てエラーで止まる場合は、「うまくいかないとき」を見てください。

### 7. サービスとして起動する

```bash
sudo -s
cd /home/actions-runner/actions-runner
./svc.sh install actions-runner
./svc.sh start
./svc.sh status
exit    # root のシェルを出ます
```

`svc.sh` は root で実行します。`install` の引数 `actions-runner` はサービスを動かすユーザーです。

GitHub の Settings、Actions、Runners に、登録した runner が Idle で表示されれば登録は完了です。Offline と表示されるときはサービスが動いていません。手順 7 の `./svc.sh status` で確認します。

runner が専用ユーザーで動いていることは、次のコマンドで確かめます。先頭の列が `actions-runner` になっていれば正しい状態です。

```bash
ps -o user,cmd -C Runner.Listener
```

その runner の Labels に `lmsc-bench` が付いているかも確認してください。付いていないと、ジョブはどの runner にも割り当てられず、Queued のまま待ちます。後から付けるには、Runners の画面で runner の名前を開き、Labels の歯車から `lmsc-bench` を追加します。

### 8. ワークフローを実行する

ワークフローが `develop`（デフォルトブランチ）に入っているかで、実行の方法が変わります。

- `develop` に入っている場合: Actions を開き、左の一覧から「IAR LMSC Tools performance benchmark (build time)」を選びます。右上の「Run workflow」を押し、`runner` に `self-hosted` を選んで実行します。
- まだ入っていない場合（PR のブランチにだけある場合）: 「Run workflow」のボタンは表示されません。このボタンはデフォルトブランチにあるワークフローにしか出ないためです。`gh` コマンドで、ブランチを指定して実行します。

  ```bash
  gh workflow run iar-lmsc-compare.yml --ref <ブランチ名> -f runner=self-hosted -f rounds=5
  ```

実行が終わったら、Summary ジョブのサマリーを開き、冒頭の表で次の点を確かめてください。

- 4 つのバージョンすべてで、Runner の名前と CPU が同じになっていること。
- Daemon の欄がバージョンごとに 2.2.1、2.3.0、2.3.1、2.4.0 になっていること。

## 計測を安定させるには

- 計測中はそのマシンでほかのジョブやアプリケーションを動かしません。
- CPU の周波数制御を、性能優先に固定します。

  ```bash
  sudo apt install -y linux-tools-common linux-tools-generic
  sudo cpupower frequency-set -g performance
  ```

- 1 回の結果で判断せず、`rounds` を増やして複数回実行します。

## うまくいかないとき

| 症状 | 確認すること |
|---|---|
| ジョブが Queued のまま動かない | Settings、Actions、Runners で runner が Idle になっているか。ラベルに `lmsc-bench` が付いているか。runner のディレクトリで `./svc.sh status` を実行して（`sudo -s` で root になります）、動いているか。 |
| GitHub の画面に表示されたコマンドをそのまま実行して登録した | 登録は済んでいるので、やり直しは要りません。画面のコマンドの最後は `./run.sh`（前面で実行）なので、ターミナルを閉じると runner が止まって Offline になります。runner のディレクトリで `./run.sh` を実行して接続を確かめ、そのあと `sudo ./svc.sh install <runner を動かすユーザー>` と `sudo ./svc.sh start` でサービスにします。普段のユーザーで登録した場合は、公開リポジトリでは危険なので、この表の「普段のユーザーで登録した runner を専用ユーザーに移したい」の手順で移します。 |
| runner が Offline のまま | runner のプロセスが動いていません。まず runner のディレクトリで `./svc.sh status` を実行して状態を見ます（root で実行します）。次に、サービスを止めて `./run.sh` を前面で実行すると、エラーがそのまま画面に出ます（`Listening for Jobs` と出れば接続できています）。サービスのログは `journalctl -u "actions.runner.*" -n 50`、runner 自身のログは `_diag/` の下にあります。よくある原因は、依存ライブラリの不足（ICU など。`installdependencies.sh` を実行したか）、`github.com` への接続の失敗（プロキシや社内ネットワーク）、サービスを起動していないことです。 |
| 「Run workflow」のボタンが出ない | ワークフローがデフォルトブランチに入っているか。入っていなければ、手順 8 の `gh workflow run` を使います。 |
| `cd /home/actions-runner/...` が `Permission denied` になる | ホームディレクトリは、ほかのユーザーから入れません。`sudo -s` で root のシェルに入り、そこで `cd` します。 |
| `permission denied while trying to connect to the Docker daemon` | `actions-runner` ユーザーが `docker` グループに入っているか（`id actions-runner`）。入れた後は、runner のディレクトリでサービスを再起動します（root で `./svc.sh stop`、`./svc.sh start`）。 |
| `installdependencies.sh` が Ubuntu 26.04 に対応していないと言って止まる | runner が必要とするライブラリ（`libicu` など）を手で入れます。それでも動かない場合は、runner の新しいバージョンが 26.04 に対応するのを待ってください。 |
| runner のディレクトリを `rm -rf` すると `_work` の中で `cannot remove` が大量に出る | ジョブはコンテナの中で root として動くので、`_work` の中身は root の所有です。普段のユーザーや `actions-runner` では消せません。消すときは `sudo rm -rf <runner のディレクトリ>` を使います。実行前に `ls -ld <runner のディレクトリ>` で、消す場所を確かめてください。 |
| 普段のユーザーで登録した runner を専用ユーザーに移したい | 1. 古い runner のディレクトリで、`sudo ./svc.sh stop` と `sudo ./svc.sh uninstall` を実行します。2. Settings、Actions、Runners でその runner の削除用のトークンを表示し、`./config.sh remove --token <トークン>` を実行します。3. 手順 3 から順にやり直します。4. 古いディレクトリを `sudo rm -rf` で消します。 |
| コンテナの取得に失敗する | マシンから `ghcr.io` に接続できるか。プロキシの設定が必要な環境か。 |
| ライセンスを取得できず、`iccarm` が終わらない | シークレット `IAR_LMS_BEARER_TOKEN` が設定されているか。ジョブには 30 分のタイムアウトがあるので、待ち続けることはありません。 |

## runner を外すとき

```bash
sudo -s
cd /home/actions-runner/actions-runner
./svc.sh stop
./svc.sh uninstall
sudo -u actions-runner ./config.sh remove --token <Settings の Runners に表示された削除用のトークン>
exit    # root のシェルを出ます
```

runner のディレクトリを消すときは、`_work` に root 所有のファイルがあるので `sudo rm -rf` を使います。
