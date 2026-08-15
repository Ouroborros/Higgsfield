#!/usr/bin/env bash
# Download all EMFT explainer assets (clips, VO, scene-11 still) from the Higgsfield CDN.
# Run inside the Higgsfield sandbox (the CDN is not reachable from every network).
set -euo pipefail

BASE="https://d8j0ntlcm91z4.cloudfront.net/user_3HmKb6LwWrRIVWHWLqo3LJxo8cT"
DL() { curl -fsSL --retry 3 -o "$1" "$BASE/$2"; echo "ok $1"; }

DL clip01.mp4  hf_20260815_120544_ee4def32-68be-4ad6-bc45-35fede6030e2.mp4
DL clip02.mp4  hf_20260815_120529_cddb50a2-e650-461b-b692-8fa946c3e0f9.mp4
DL clip03.mp4  hf_20260815_120544_56abb45d-13e4-4156-83b0-ab71312dd7b7.mp4
DL clip04.mp4  hf_20260815_120529_fd26aabe-4d23-4f76-9c6d-76ecc19dbd90.mp4
DL clip05.mp4  hf_20260815_120529_8c607e6b-75fa-4b50-9c74-5408c4fd409f.mp4
DL clip06.mp4  hf_20260815_120529_3a4caca0-6746-43f8-9079-2687dcfed0eb.mp4
DL clip07.mp4  hf_20260815_120529_f42d4669-3034-4817-9c56-d304098ec8ae.mp4
DL clip08.mp4  hf_20260815_120544_564b4d31-6016-4666-bbc0-83443c8c469d.mp4
DL clip09a.mp4 hf_20260815_120529_a12fafe6-8298-41be-8fbe-ef7cce5abf23.mp4
DL clip09b.mp4 hf_20260815_120529_2eb13705-566b-44d1-9d67-a6113757cabc.mp4
DL clip09c.mp4 hf_20260815_120544_5f41acdb-5b13-4563-b220-609d32d60c2a.mp4
DL clip10.mp4  hf_20260815_120529_d9bf51d3-d551-4b95-b9c5-c08b15fbf755.mp4
DL scene11.png hf_20260815_111926_723bedbd-26db-4262-b62a-0c9ef62f56e4.png

DL vo01.wav hf_20260815_120551_17f0a824-4987-4d05-b21a-dc4751ed7ade.wav
DL vo02.wav hf_20260815_120551_b9a0d75b-2b4c-49e8-b298-07a3e9274745.wav
DL vo03.wav hf_20260815_120551_bd419677-57af-4a6b-acc2-e429587e4c25.wav
DL vo04.wav hf_20260815_120552_c82e28e6-e625-4940-90c9-6e978ab61680.wav
DL vo05.wav hf_20260815_120551_1ff4a7e1-0f14-4bac-9aae-38ef475ecacc.wav
DL vo06.wav hf_20260815_120551_fb4396ab-2cf5-47a0-97eb-2a3e9f01a780.wav
DL vo07.wav hf_20260815_120551_b4ac5941-aae6-4a3d-acdc-4ccfba3a9e13.wav
DL vo08.wav hf_20260815_120551_c6c85943-f7e3-47da-bf95-516bc52db921.wav
DL vo09.wav hf_20260815_120551_86bc8231-01ec-4150-9269-c3b4fd1a71a0.wav
DL vo10.wav hf_20260815_120551_429cd47a-8d9a-431f-b6ea-ead7e62c26aa.wav

echo "All assets downloaded."
